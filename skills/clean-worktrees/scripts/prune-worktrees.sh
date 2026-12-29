#!/usr/bin/env bash
# prune-worktrees.sh: remove the worktrees that are safe to prune, with their
# branches, and list every other worktree with the reason it stays.
#
#   prune-worktrees.sh [all]
#   prune-worktrees.sh [all] --remove <path> [--remove <path>]...
#
# It reads every worktree of the repo the current folder is in, wherever the
# worktree is on disk. `all` adds every repo that has a worktree the checkout
# resolver lists under the worktree roots, ours and T3 Code's
# (`checkout.sh root-worktrees`). The main checkout is never touched and never
# printed. Every worktree is judged first, then the
# safe ones are removed.
#
# A worktree that a live process has as its working folder, or a folder in
# it, stays: a terminal pane's shell, a dev server. The working folders come
# from ${PRUNE_WORKTREES_PROC:-/proc} on Linux, else from lsof on macOS, and
# only of the processes this user can see: another user's shell in a
# worktree is not seen. They are read before any worktree is judged, and
# again after the GitHub calls, just before the first removal.
#
# --remove: only the worktrees the user named, each removed with --force
# whatever its reason, unless the session is in it, a live process is in it,
# or it is locked. Its branch goes by the same rule as below; a branch git
# will not take with -d stays.
#
# Safe to prune: a clean worktree whose PR is merged on GitHub with the branch
# tip as its last commit; the branch goes with `git branch -D`. Or, with no
# PR, a clean worktree whose branch tip is in the default branch; the branch
# goes with `git branch -d`. A repo with no GitHub remote gets only the second
# test, and no gh call. The default branch is origin/HEAD, read from local
# refs with no fetch; a repo with no origin/HEAD keeps every worktree.
#
# A local branch that no worktree holds, and that is not the default branch,
# is judged the same way and deleted with the same flag. It prints a line only
# when deleted, when git refuses, or when its PR merged at another commit.
# Not with --remove.
#
# Prints, in this order:
#   in-use check not possible: <why>  when neither /proc nor lsof can say;
#                                    the rest runs as without the check
#   kept <path> (<size>): <reason>   one per worktree that stays. The reasons:
#     `this session is in it`, `in use by <command> (pid <n>)`, `locked`,
#     `detached HEAD`,
#     `<n> uncommitted files`, `PR #<n> open`, `PR #<n> closed, not merged`,
#     `PR #<n> merged, tip is not its last commit`,
#     `<n> commits not on GitHub` (a branch with no PR), `no PR`,
#     `not in <default>` (a repo with no GitHub remote),
#     `no origin/HEAD` (a repo with no origin/HEAD),
#     `its repo is gone` (all: a folder under the root whose repo is deleted)
#   kept branch <b>: <reason>        a free branch whose merged PR is not at
#                                    its tip, or that git refused to delete
#   cleared <n> stale entries        when folders were gone
#   removed <path> (<size>), branch <b> deleted (-D|-d)
#   removed <path> (<size>), branch <b> kept: git branch -d refused
#                                    one of these per worktree removed
#   deleted branch <b> (-D|-d)       one per free branch deleted
#   freed <total>                    after the removed lines, their sizes summed;
#                                    `freed size ?` when one of them is unknown
#   nothing to prune                 when nothing was cleared or removed
# A size is the worktree's disk use from `du -sk`: `<1M`, whole M, or G with
# one decimal, as in `412M` or `1.2G`; `size ?` when du fails.
# A path under $HOME is printed with ~.
# Exit 1: `stop: <why>` on stderr, and nothing was removed.
# Exit 64: a wrong command line, its usage on stderr, and nothing was removed.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$here/../../../core/die.sh"
checkout="$here/../../../core/git/checkout.sh"
. "$here/../../../core/github/gh.sh"
# The .git directory a checkout or worktree belongs to, symlinks resolved.
common_dir() {
  local d
  d="$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" && [ -n "$d" ] || return 1
  (cd "$d" && pwd -P)
}
# show <path>: the path, with $HOME written as ~.
show() { case "$1" in "$HOME"/*) printf '~%s' "${1#"$HOME"}" ;; *) printf '%s' "$1" ;; esac; }

# pr_of <owner/repo> <branch>: `<number> <STATE> <headRefOid>` of the
# branch's newest PR, or nothing when it has none. gh fails: the stop line,
# with gh's last error line, on stderr, and exit 1.
pr_of() {
  gh_or_stop pr list -R "$1" --head "$2" --state all --limit 1 \
    --json number,state,headRefOid --jq '.[] | "\(.number) \(.state) \(.headRefOid)"'
  printf '%s' "$out"
}

# Fields of a record. Not a tab: read collapses empty tab-split fields.
sep=$'\x1f'
kept=()       # <path> SEP <reason>
removals=()   # <main> SEP <path> SEP <branch> SEP <flag> SEP <--force or empty>
stale=()      # <main> SEP <entries whose folder is gone>
branch_dels=()  # <main> SEP <branch> SEP <flag>: free branches to delete
branch_kept=()  # <branch> SEP <reason>: free branches worth naming

# plural <n> <one> <many>: `<n> <one>` or `<n> <many>`.
plural() { if [ "$1" -eq 1 ]; then printf '%s %s' "$1" "$2"; else printf '%s %s' "$1" "$3"; fi; }

# size_of <path>: the folder's disk use in KiB, or `?` when du fails.
size_of() {
  local k
  k="$(du -sk "$1" 2>/dev/null | cut -f1)" && [ -n "$k" ] || { printf '?'; return; }
  printf '%s' "$k"
}

# human <KiB or ?>: `<1M` under 1 MiB, whole M under 1 GiB, else G with one
# decimal; `size ?` for `?`.
human() {
  local g
  if [ "$1" = "?" ]; then printf 'size ?'
  elif [ "$1" -lt 1024 ]; then printf '<1M'
  elif [ "$1" -lt 1048576 ]; then printf '%sM' "$(($1 / 1024))"
  else g=$(($1 * 10 / 1048576)); printf '%s.%sG' "${g%?}" "${g#"${g%?}"}"; fi
}

# judge <main> <owner/repo> <path> <branch> <locked> <default ref>: sets `flag` to the
# branch flag (-D or -d) when the worktree is safe to prune, else `reason` to
# why it stays. The first reason that holds is the one given.
judge() {
  local main="$1" slug="$2" path="$3" branch="$4" locked="$5" ref="$6" n phys user
  flag="" reason=""
  phys="$(cd "$path" 2>/dev/null && pwd -P)" || phys=""
  if [ "$phys" = "$session" ]; then reason="this session is in it"; return; fi
  if [ -n "$phys" ]; then
    user="$(in_use "$phys")"
    [ -z "$user" ] || { reason="in use by $user"; return; }
  fi
  [ "$locked" -eq 0 ] || { reason="locked"; return; }
  [ -n "$ref" ] || { reason="no origin/HEAD"; return; }
  [ -n "$branch" ] || { reason="detached HEAD"; return; }
  n="$(git -C "$path" status --porcelain | wc -l | tr -d ' ')"
  [ "$n" -eq 0 ] || { reason="$(plural "$n" "uncommitted file" "uncommitted files")"; return; }
  verdict "$main" "$slug" "$branch" "$ref"
}

# verdict <main> <owner/repo> <branch> <default ref>: sets `flag` to the
# branch flag (-D or -d) when the branch is safe to delete, else `reason` to
# why it stays. A worktree's own checks come first, in judge.
verdict() {
  local main="$1" slug="$2" branch="$3" ref="$4" tip n pr="" num="" state="" oid=""
  flag="" reason=""
  tip="$(git -C "$main" rev-parse "refs/heads/$branch")"
  if [ -n "$slug" ]; then
    # Every worktree is judged before the first removal, so a stop here
    # removes nothing.
    pr="$(pr_of "$slug" "$branch")" || exit 1
    read -r num state oid <<<"$pr" || true
  fi
  case "$state" in
    MERGED)
      if [ "$oid" = "$tip" ]; then flag="-D"
      else reason="PR #$num merged, tip is not its last commit"; fi
      return ;;
    OPEN) reason="PR #$num open"; return ;;
    CLOSED) reason="PR #$num closed, not merged"; return ;;
  esac
  # No PR, or no GitHub: git's own test.
  if git -C "$main" merge-base --is-ancestor "$tip" "$ref"; then flag="-d"; return; fi
  [ -n "$slug" ] || { reason="not in $ref"; return; }
  # A squash-merged branch's commits are on no remote ref, so this count is
  # only read for a branch with no PR.
  n="$(git -C "$main" rev-list --count "refs/heads/$branch" --not --remotes=origin)"
  [ "$n" -eq 0 ] || { reason="$(plural "$n" "commit not on GitHub" "commits not on GitHub")"; return; }
  reason="no PR"
}

# live_cwds: one `<pid> SEP <command> SEP <folder>` line per live process this
# user can see, from /proc when it is there, else from lsof. Neither can say:
# the reason on stdout, and return 1.
live_cwds() {
  local d c n out line pid="" rc=0 proc="${PRUNE_WORKTREES_PROC:-/proc}"
  if [ -e "$proc/self/cwd" ]; then
    for d in "$proc"/[0-9]*; do
      c="$(readlink "$d/cwd" 2>/dev/null)" || continue
      n="$(cat "$d/comm" 2>/dev/null)" || n="?"
      printf '%s%s%s%s%s\n' "${d##*/}" "$sep" "$n" "$sep" "$c"
    done
    return 0
  fi
  command -v lsof >/dev/null || { printf 'no /proc and no lsof'; return 1; }
  out="$(lsof +c 0 -a -d cwd -Fpcn 2>/dev/null)" || rc=$?
  [ "$rc" -eq 0 ] || [ -n "$out" ] || { printf 'lsof failed'; return 1; }
  while IFS= read -r line; do
    case "$line" in
      p*) pid="${line#p}" ;;
      c*) n="${line#c}" ;;
      n*) printf '%s%s%s%s%s\n' "$pid" "$sep" "$n" "$sep" "${line#n}" ;;
    esac
  done <<<"$out"
}

# in_use <physical path>: `<command> (pid <n>)` of the first live process whose
# working folder is the worktree or a folder in it; nothing when none is.
in_use() {
  local u rest c
  for u in ${users[@]+"${users[@]}"}; do
    rest="${u#*"$sep"}"; c="${rest#*"$sep"}"
    case "$c" in "$1"|"$1"/*) printf '%s (pid %s)' "${rest%%"$sep"*}" "${u%%"$sep"*}"; return ;; esac
  done
}

# named <path>: whether the user named this worktree with --remove.
named() {
  local p
  for p in ${names[@]+"${names[@]}"}; do [ "$p" = "$1" ] && return 0; done
  return 1
}

# sort_one <main> <owner/repo> <path> <branch> <locked> <default ref>: puts one worktree in
# kept or removals. With --remove, only a named worktree, and it is removed
# whatever the reason, unless the session is in it, a process uses it, or it
# is locked; its branch
# keeps the flag judge gives, -d for any reason.
sort_one() {
  local main="$1" path="$3" branch="$4"
  if [ "${#names[@]}" -gt 0 ]; then
    named "$path" || return 0
    found+=("$path")
    judge "$@"
    [ "$reason" != "this session is in it" ] || die "this session is in $(show "$path")"
    case "$reason" in locked|"in use by "*) kept+=("$path$sep$reason"); return ;; esac
    removals+=("$main$sep$path$sep$branch$sep${flag:--d}$sep--force")
    return
  fi
  judge "$@"
  if [ -n "$flag" ]; then removals+=("$main$sep$path$sep$branch$sep$flag$sep")
  else kept+=("$path$sep$reason"); fi
}

# sort_repo <main>: sorts every worktree of the repo but the main checkout,
# which the checkout resolver lists first. An entry whose folder is gone
# (`prunable`) is only counted, for `git worktree prune`.
sort_repo() {
  local main="$1" slug ref path branch locked gone b l g w n=0 stale_n=0 held=()
  slug="$(bash "$checkout" slug "$main" 2>/dev/null)" || slug=""
  # No fetch; local refs only.
  ref="$(git -C "$main" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)" || ref=""
  if named "$main"; then die "$(show "$main") is the main checkout"; fi
  while read -r b l g w; do
    n=$((n + 1)); [ "$n" -gt 1 ] || continue
    branch="${b#BRANCH=}"; locked="${l#LOCKED=}"; gone="${g#PRUNABLE=}"; path="${w#WORKTREE=}"
    held+=("$branch")
    if [ "$gone" -eq 1 ]; then stale_n=$((stale_n + 1))
    else sort_one "$main" "$slug" "$path" "$branch" "$locked" "$ref"; fi
  done < <(bash "$checkout" worktrees "$main")
  [ "$stale_n" -eq 0 ] || [ "${#names[@]}" -gt 0 ] || stale+=("$main$sep$stale_n")
  [ "${#names[@]}" -eq 0 ] && [ -n "$ref" ] || return 0
  # The loop above skips the main checkout, so its branch is held here.
  held+=("$(git -C "$main" symbolic-ref --quiet --short HEAD 2>/dev/null || true)")
  while IFS= read -r branch; do
    [ "$branch" != "${ref#origin/}" ] || continue
    is_held "$branch" ${held[@]+"${held[@]}"} && continue
    verdict "$main" "$slug" "$branch" "$ref"
    if [ -n "$flag" ]; then branch_dels+=("$main$sep$branch$sep$flag")
    else case "$reason" in "PR #"*" merged, tip is not its last commit") branch_kept+=("$branch$sep$reason") ;; esac; fi
  done < <(git -C "$main" for-each-ref --format='%(refname:lstrip=2)' refs/heads/)
}

# is_held <branch> <held>...: whether a worktree has the branch checked out.
is_held() {
  local b="$1" h; shift
  for h in "$@"; do [ "$h" = "$b" ] && return 0; done
  return 1
}

usage="usage: prune-worktrees.sh [all] [--remove <path>]..."
all=0
names=()      # --remove paths, physical
found=()      # the names that are worktrees
while [ $# -gt 0 ]; do
  case "$1" in
    all) all=1; shift ;;
    --remove)
      [ -n "${2:-}" ] || die_usage "$usage" "--remove needs a path"
      [ -d "$2" ] || die "no folder at $2"
      names+=("$(cd "$2" && pwd -P)"); shift 2 ;;
    *) die_usage "$usage" "unexpected argument: $1" ;;
  esac
done

repos=()      # main checkouts, each once
add_repo() {
  local r
  for r in ${repos[@]+"${repos[@]}"}; do [ "$r" = "$1" ] && return 0; done
  repos+=("$1")
}

# The repo this session is in, and the worktree it is in, which stays.
session=""
if cd_git="$(common_dir "$PWD")"; then
  add_repo "${cd_git%/.git}"
  session="$(cd "$(git -C "$PWD" rev-parse --show-toplevel)" && pwd -P)"
elif [ "$all" -eq 0 ]; then
  die "not in a git repo"
fi
# root_worktree <path>: adds the repo of a worktree under the root, or keeps
# the folder when its repo is gone.
root_worktree() {
  local g
  if g="$(common_dir "$1")"; then add_repo "${g%/.git}"
  else kept+=("$1${sep}its repo is gone"); fi
}
if [ "$all" -eq 1 ]; then
  listed="$(bash "$checkout" root-worktrees)"
  while IFS= read -r d; do
    [ -z "$d" ] || root_worktree "$d"
  done <<<"$listed"
fi
# load_users: every live process's working folder into `users`. Neither /proc
# nor lsof can say: `in_use_note` holds why, and `users` stays as it was.
users=()      # <pid> SEP <command> SEP <folder>
in_use_note=""
load_users() {
  local cwds l
  if cwds="$(live_cwds)"; then
    users=()
    while IFS= read -r l; do [ -z "$l" ] || users+=("$l"); done <<<"$cwds"
  else
    # The check could not run: warn and go on, see docs/adr/0054-a-failed-in-use-check-warns-and-goes-on.md
    in_use_note="$cwds"
  fi
}
load_users
for r in ${repos[@]+"${repos[@]}"}; do sort_repo "$r"; done
for p in ${names[@]+"${names[@]}"}; do
  named_found=0
  for q in ${found[@]+"${found[@]}"}; do [ "$q" = "$p" ] && named_found=1; done
  [ "$named_found" -eq 1 ] || die "$(show "$p") is not a worktree of $(show "${repos[0]:-this repo}")"
done
# A process can enter a worktree while the GitHub calls run: read the working
# folders again, and keep each worktree to remove that one is in now.
if [ -z "$in_use_note" ] && [ "${#removals[@]}" -gt 0 ]; then
  load_users
  still=()
  for r in "${removals[@]}"; do
    IFS="$sep" read -r main path branch flag force <<<"$r"
    user="$(in_use "$(cd "$path" && pwd -P)")"
    if [ -n "$user" ]; then kept+=("$path${sep}in use by $user"); else still+=("$r"); fi
  done
  removals=(${still[@]+"${still[@]}"})
fi

[ -z "$in_use_note" ] || printf 'in-use check not possible: %s\n' "$in_use_note"
for k in ${kept[@]+"${kept[@]}"}; do
  printf 'kept %s (%s): %s\n' "$(show "${k%%"$sep"*}")" "$(human "$(size_of "${k%%"$sep"*}")")" "${k#*"$sep"}"
done
for k in ${branch_kept[@]+"${branch_kept[@]}"}; do
  printf 'kept branch %s: %s\n' "${k%%"$sep"*}" "${k#*"$sep"}"
done
done_any=0
freed=0       # KiB of the removed worktrees, or ? when one is unknown
for st in ${stale[@]+"${stale[@]}"}; do
  git -C "${st%%"$sep"*}" worktree prune
  printf 'cleared %s\n' "$(plural "${st#*"$sep"}" "stale entry" "stale entries")"
  done_any=1
done
for r in ${removals[@]+"${removals[@]}"}; do
  IFS="$sep" read -r main path branch flag force <<<"$r"
  k="$(size_of "$path")"
  if [ "$k" = "?" ] || [ "$freed" = "?" ]; then freed="?"; else freed=$((freed + k)); fi
  git -C "$main" worktree remove ${force:+"$force"} "$path"
  if [ -z "$branch" ]; then
    printf 'removed %s (%s)\n' "$(show "$path")" "$(human "$k")"
  elif git -C "$main" branch "$flag" "$branch" >/dev/null 2>&1; then
    printf 'removed %s (%s), branch %s deleted (%s)\n' "$(show "$path")" "$(human "$k")" "$branch" "$flag"
  else
    printf 'removed %s (%s), branch %s kept: git branch %s refused\n' "$(show "$path")" "$(human "$k")" "$branch" "$flag"
  fi
  done_any=1
done
for d in ${branch_dels[@]+"${branch_dels[@]}"}; do
  IFS="$sep" read -r main branch flag <<<"$d"
  if git -C "$main" branch "$flag" "$branch" >/dev/null 2>&1; then
    printf 'deleted branch %s (%s)\n' "$branch" "$flag"
    done_any=1
  else
    printf 'kept branch %s: git branch %s refused\n' "$branch" "$flag"
  fi
done
[ "${#removals[@]}" -eq 0 ] || printf 'freed %s\n' "$(human "$freed")"
[ "$done_any" -eq 1 ] || echo "nothing to prune"
