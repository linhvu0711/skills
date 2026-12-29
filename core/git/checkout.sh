#!/usr/bin/env bash
# checkout.sh: find a repo's main checkout, make or reuse a worktree for a
# branch, name a checkout's GitHub repo (`checkout.sh slug <dir>`), print the
# folders that can hold a repo's worktrees (`checkout.sh folders <dir>`), list
# every worktree folder under the roots (`checkout.sh root-worktrees`), name the
# worktree that holds a branch (`checkout.sh holder <dir> <branch>`), and name
# where a branch is (`checkout.sh branch-at <dir> <branch>`).
#
#   checkout.sh <owner/repo> <branch> [--base <ref>] [--in <worktree>]
#
# The main checkout is the one the repo map names
# (${KICKOFF_REPO_MAP:-$HOME/.config/kickoff/repos.tsv}, `owner/repo<TAB>path`),
# else the current folder when its origin is <owner/repo>, else the one clone
# of it under ${KICKOFF_DEV_ROOT:-$HOME/development}. A checkout found without
# the map is added to it; a stale map line is dropped.
#
# A new worktree goes to
# ${WORKTREES_ROOT:-$HOME/development/worktrees}/<owner>/<repo>/<branch>, with
# every `/` in the branch written as `-`. Shared by /build-and-prove, /grill,
# and /ready-pr through worktree.md, /run-in-t3, restack.sh,
# prune-worktrees.sh, orchestrate.sh, and audit-agent-sessions's github.py.
#
# - A worktree of the repo is on the branch, clean, in any folder: reused.
# - The branch exists locally: the worktree checks it out.
# - It exists only on origin: fetched and tracked.
# - It exists nowhere: made from --base (fetched from origin first).
# - --in names a worktree of the repo, such as the one a T3 thread is tied to:
#   a branch no worktree holds is checked out there, by the same three rules,
#   and no worktree is made. Uncommitted changes in it stop the script, and
#   nothing is switched.
#
# A worktree it makes or reuses gets each file of the main checkout that the
# main checkout's .worktreeinclude lists and git ignores, such as .dev.vars,
# when the worktree lacks it. The list is .gitignore patterns at the repo root,
# the file Claude Code, the Codex app, and Conductor read for the same job. A
# file inside a folder git ignores whole, as node_modules/, is copied only when
# a list line starts with that folder. Stderr names the files, never their
# contents, one line each, only when it has a name:
#   worktreeinclude: copied <names>
#   worktreeinclude: not in the main checkout, skipped: <plain list lines>
#   worktreeinclude: not git-ignored, skipped: <plain list lines>
#   worktreeinclude: could not copy, skipped: <names>
# None of them stops it.
#
# The default branch is GitHub's; when gh fails, origin/HEAD's; when both
# fail, it stops and says how to set origin/HEAD.
#
# Exit 0: one line,
# `MAIN=<dir> WORKTREE=<dir> BRANCH=<b> DEFAULT=<b> STATE=<created|reused|switched> FROM=<what>`.
# Exit 1: `stop: <why>` on stderr. Nothing is half done.
# Exit 3: no checkout of <owner/repo> on this machine, `stop: <why>` on
# stderr. The main form below exits 3 the same way.
# Exit 64: a wrong command line, its usage on stderr.
#
#   checkout.sh main <owner/repo>
#
# Finds only the main checkout, by the order above, with no gh call. Exit 0:
# one line, `FROM=<map|cwd|search> MAIN=<dir>`, the path last.
#
#   checkout.sh slug <dir>
#
# Names the GitHub repo of the checkout at <dir> by its origin, as
# origin_is reads it. Exit 0: one line, `owner/repo`. No GitHub origin:
# `stop: <dir> has no GitHub remote`.
#
#   checkout.sh worktrees <dir>
#
# Lists every worktree of the repo <dir> is in, the main checkout (or the
# bare repo) first, as git lists them, one line each:
# `BRANCH=<b> LOCKED=<0|1> PRUNABLE=<0|1> WORKTREE=<path>`. BRANCH is empty on
# a detached HEAD and on the bare repo; PRUNABLE=1 is a worktree whose folder is gone. The path
# comes last, so `read` keeps a space in it.
#
#   checkout.sh folders <dir>
#
# Prints each folder that can hold the worktrees of the repo <dir> is in, one
# per line, whether it is on disk or not:
# ${WORKTREES_ROOT:-$HOME/development/worktrees}/<owner>/<repo>, when the repo
# has a GitHub origin, then <T3's worktree folder>/<the main checkout's folder
# name>, for T3 Code's folder and each one its Worktree location setting names
# or named before. Two repos whose main checkouts have one folder name share
# T3's folder.
#
#   checkout.sh root-worktrees
#
# Lists each worktree folder under the root and under each of T3 Code's
# worktree folders, one path per line, in either shape:
# <root>/<owner>/<repo>/<branch>, or <root>/<repo>/<branch>, the older one,
# which is also T3's.
# A folder counts when it holds a .git file. No root on disk: nothing, exit 0.
# prune-worktrees.sh's `all` reads it.
#
#   checkout.sh holder <dir> <branch>
#
# Names the worktree of the repo <dir> is in that has <branch> checked out,
# from the `worktrees` lines. Exit 0: its path, one line, or nothing when no
# worktree holds the branch.
#
#   checkout.sh branch-at <dir> <branch>
#
# Names where <branch> is: `local`, `origin`, or `nowhere`, one line.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$here/../die.sh"
. "$here/../github/gh.sh"
tmps=(); trap 'rm -f ${tmps[@]+"${tmps[@]}"}' EXIT

# The .git directory a checkout or worktree belongs to, symlinks resolved.
common_dir() {
  local d
  d="$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" && [ -n "$d" ] || return 1
  (cd "$d" && pwd -P)
}
# worktrees <dir>: the lines of the `worktrees` form, from
# `git worktree list --porcelain`.
worktrees() {
  local listed line path="" branch="" locked=0 gone=0
  listed="$(git -C "$1" worktree list --porcelain 2>/dev/null)" || die "not a git checkout: $1"
  while IFS= read -r line; do
    case "$line" in
      "worktree "*) path="${line#worktree }"; branch=""; locked=0; gone=0 ;;
      "branch refs/heads/"*) branch="${line#branch refs/heads/}" ;;
      locked|"locked "*) locked=1 ;;
      prunable|"prunable "*) gone=1 ;;
      "")
        if [ -n "$path" ]; then
          printf 'BRANCH=%s LOCKED=%s PRUNABLE=%s WORKTREE=%s\n' "$branch" "$locked" "$gone" "$path"
        fi
        path="" ;;
    esac
  done < <(printf '%s\n\n' "$listed")
}

# main_of <worktrees lines>: the path of the main checkout, which git lists first.
main_of() {
  local first
  IFS= read -r first <<<"$1"
  printf '%s\n' "${first#* WORKTREE=}"
}
# held_by <worktrees lines> <branch>: the path of the worktree that has the
# branch checked out, or nothing.
held_by() {
  local b w
  while read -r b _ _ w; do
    if [ "$b" = "BRANCH=$2" ]; then printf '%s\n' "${w#WORKTREE=}"; break; fi
  done <<<"$1"
}
# branch_at <dir> <branch>: where the branch is, as the `branch-at` form says.
branch_at() {
  if git -C "$1" show-ref --verify --quiet "refs/heads/$2"; then echo local
  elif git -C "$1" ls-remote --exit-code --heads origin "$2" >/dev/null 2>&1; then echo origin
  else echo nowhere
  fi
}

# worktree_root: the folder every worktree of every repo goes under.
worktree_root() {
  printf '%s' "${WORKTREES_ROOT:-$HOME/development/worktrees}"
}
# repo_folder <owner/repo>: the folder that holds the repo's worktrees.
repo_folder() {
  printf '%s/%s' "$(worktree_root)" "$1"
}
# t3_roots: each folder T3 Code keeps worktrees in, one per line: its own, then
# the one its Worktree location setting names and the ones it named before.
t3_roots() {
  local home="${T3CODE_HOME:-$HOME/.t3}" d
  printf '%s/worktrees\n' "$home"
  [ -f "$home/userdata/settings.json" ] || return 0
  if ! command -v jq >/dev/null; then
    printf "warn: jq is not installed; the worktree folders T3 Code's settings name are not read\n" >&2
    return 0
  fi
  while IFS= read -r d; do
    case "$d" in "~"|"~/"*) d="$HOME${d#\~}" ;; esac
    while [ "$d" != "${d%/}" ]; do d="${d%/}"; done
    case "$d" in /*) printf '%s\n' "$d" ;; esac
  done < <(jq -r '.worktreesDirectory, .previousWorktreesDirectories[]? | strings' "$home/userdata/settings.json")
}
# root_worktrees: each folder under a root that holds a .git file, in either
# shape: <root>/<repo>/<branch> is never looked inside; any other folder two
# down holds <root>/<owner>/<repo>/<branch> worktrees.
root_worktrees() {
  local d e root
  while IFS= read -r root; do
    for d in "$root"/*/*; do
      if [ -f "$d/.git" ]; then printf '%s\n' "$d"; continue; fi
      [ -d "$d" ] || continue
      for e in "$d"/*; do
        if [ -f "$e/.git" ]; then printf '%s\n' "$e"; fi
      done
    done
  done < <({ worktree_root; echo; t3_roots; } | awk '!seen[$0]++')
}
# folders <dir>: the lines of the `folders` form.
folders() {
  local listed slug name root
  listed="$(worktrees "$1")" || exit 1
  slug="$(origin_slug "$1")"; name="$(basename "$(main_of "$listed")")"
  if [ -n "$slug" ]; then printf '%s\n' "$(repo_folder "$slug")"; fi
  while IFS= read -r root; do printf '%s/%s\n' "$root" "$name"; done < <(t3_roots | awk '!seen[$0]++')
}

map="${KICKOFF_REPO_MAP:-$HOME/.config/kickoff/repos.tsv}"
dev_root="${KICKOFF_DEV_ROOT:-$HOME/development}"

# github_slug <url>: owner/repo of a GitHub URL, or nothing.
github_slug() {
  case "$1" in
    *github.com[:/]*) printf '%s' "$1" | sed -E 's#\.git$##; s#/$##; s#.*github\.com[:/]##' ;;
  esac
}
# origin_slug <dir>: owner/repo of the checkout's origin, or nothing. The
# URL git uses after insteadOf names it when it is on GitHub, so an alias such
# as gh:acme/app counts; else the URL as configured does, so a rewrite to a
# local mirror never hides it. One checkout never names two repos. It always
# returns 0, since a failing $(...) under set -e would exit before a caller's
# own stop line.
origin_slug() {
  local raw eff
  eff="$(github_slug "$(git -C "$1" remote get-url origin 2>/dev/null || true)")"
  if [ -n "$eff" ]; then printf '%s' "$eff"; return 0; fi
  raw="$(git -C "$1" config --get remote.origin.url 2>/dev/null || true)"
  github_slug "$raw"
  return 0
}
# origin_is <dir> <owner/repo>: the checkout's origin is that GitHub repo.
origin_is() {
  local s
  s="$(origin_slug "$1")"
  [ -n "$s" ] && [ "$s" = "$2" ]
}
is_main_checkout() { [ -d "$1/.git" ]; }  # a .git file is a worktree

# find_main <owner/repo>: sets main and main_from (map, cwd, or search) by the
# order in the header, and writes a find to the map. Stops on none or several.
find_main() {
  local slug="$1" cand tmp gitdir d matches
  main=""; main_from=""
  if [ -f "$map" ]; then
    cand="$(awk -F'\t' -v s="$slug" '$1==s {print $2; exit}' "$map")"
    if [ -n "$cand" ]; then
      if is_main_checkout "$cand" && origin_is "$cand" "$slug"; then
        main="$cand"; main_from="map"
      else
        printf 'map entry for %s is stale (%s), dropping it\n' "$slug" "$cand" >&2
        tmp="$(mktemp "$(dirname "$map")/.$(basename "$map").XXXXXX")"; tmps+=("$tmp")
        awk -F'\t' -v s="$slug" '$1!=s' "$map" >"$tmp"; mv "$tmp" "$map"
      fi
    fi
  fi
  if [ -z "$main" ] && is_main_checkout "$PWD" && origin_is "$PWD" "$slug"; then
    main="$PWD"; main_from="cwd"
  fi
  if [ -z "$main" ]; then
    matches=()
    while IFS= read -r gitdir; do
      d="${gitdir%/.git}"
      if origin_is "$d" "$slug"; then matches+=("$d"); fi
    done < <(find "$dev_root" -maxdepth 6 -type d -name .git -not -path '*/node_modules/*' 2>/dev/null | sort)
    case "${#matches[@]}" in
      0) printf 'stop: no checkout of %s under %s. Clone it, or add a line to %s: %s<TAB>/path\n' "$slug" "$dev_root" "$map" "$slug" >&2; exit 3 ;;
      1) main="${matches[0]}"; main_from="search" ;;
      *) die "several checkouts of $slug: ${matches[*]}. Add the right one to $map: $slug<TAB>/path" ;;
    esac
  fi
  if [ "$main_from" != "map" ]; then
    mkdir -p "$(dirname "$map")"
    printf '%s\t%s\n' "$slug" "$main" >>"$map"
  fi
}

# default_branch <owner/repo> <main>: sets default to GitHub's default branch;
# when gh fails, origin/HEAD's, with no fetch. When both fail, the stop line
# and exit 1.
default_branch() {
  if gh_out repo view "$1" --json defaultBranchRef -q .defaultBranchRef.name; then default="$out"; else default=""; fi
  if [ -z "$default" ]; then
    default="$(git -C "$2" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)" || default=""
    default="${default#origin/}"
  fi
  [ -n "$default" ] && return 0
  printf 'stop: could not find the default branch of %s: gh failed and origin/HEAD is not set. Set it with: git -C %s remote set-head origin --auto\n' "$1" "$2" >&2
  exit 1
}

# The forms that make no worktree.
case "${1:-}" in
  slug)
    [ $# -eq 2 ] && [ -n "$2" ] || die_usage "usage: checkout.sh slug <dir>"
    s="$(origin_slug "$2")"
    [ -n "$s" ] || die "$2 has no GitHub remote"
    printf '%s\n' "$s"; exit 0 ;;
  worktrees)
    [ $# -eq 2 ] && [ -n "$2" ] || die_usage "usage: checkout.sh worktrees <dir>"
    worktrees "$2"; exit 0 ;;
  holder)
    [ $# -eq 3 ] && [ -n "$2" ] && [ -n "$3" ] || die_usage "usage: checkout.sh holder <dir> <branch>"
    listed="$(worktrees "$2")" || exit 1
    held_by "$listed" "$3"; exit 0 ;;
  branch-at)
    [ $# -eq 3 ] && [ -n "$2" ] && [ -n "$3" ] || die_usage "usage: checkout.sh branch-at <dir> <branch>"
    branch_at "$2" "$3"; exit 0 ;;
  root-worktrees)
    [ $# -eq 1 ] || die_usage "usage: checkout.sh root-worktrees"
    root_worktrees; exit 0 ;;
  folders)
    [ $# -eq 2 ] && [ -n "$2" ] || die_usage "usage: checkout.sh folders <dir>"
    folders "$2"; exit 0 ;;
  main)
    [ $# -eq 2 ] && [[ "$2" =~ ^[^/]+/[^/]+$ ]] || die_usage "usage: checkout.sh main <owner/repo>"
    find_main "$2"
    printf 'FROM=%s MAIN=%s\n' "$main_from" "$main"; exit 0 ;;
esac

usage="usage: checkout.sh <owner/repo> <branch> [--base <ref>] [--in <worktree>]"
slug=""; branch=""; base=""; into=""
while [ $# -gt 0 ]; do
  case "$1" in
    --base) [ -n "${2:-}" ] || die_usage "$usage" "--base needs a ref"; base="$2"; shift 2 ;;
    --in) [ -n "${2:-}" ] || die_usage "$usage" "--in needs a worktree"; into="$2"; shift 2 ;;
    -*) die_usage "$usage" "unknown flag $1" ;;
    *) if [ -z "$slug" ]; then slug="$1"; elif [ -z "$branch" ]; then branch="$1"; else die_usage "$usage" "unexpected argument: $1"; fi; shift ;;
  esac
done
[ -n "$slug" ] && [ -n "$branch" ] || die_usage "$usage"
[[ "$slug" =~ ^[^/]+/[^/]+$ ]] || die_usage "$usage" "not owner/repo: $slug"

find_main "$slug"

git -C "$main" check-ref-format --branch "$branch" >/dev/null 2>&1 || die "not a valid branch name: $branch"

default_branch "$slug" "$main"

dir="$(repo_folder "$slug")/$(printf '%s' "$branch" | tr '/' '-')"

# done_line <worktree> <state> <from>: the exit 0 line.
done_line() {
  printf 'MAIN=%s WORKTREE=%s BRANCH=%s DEFAULT=%s STATE=%s FROM=%s\n' "$main" "$1" "$branch" "$default" "$2" "$3"
}

# names <head> <name...>: one stderr line, `worktreeinclude: <head><names>`,
# the names joined by `, `; nothing when no name is given.
names() {
  local head="$1" joined
  shift
  [ $# -gt 0 ] || return 0
  joined="$(printf '%s, ' "$@")"
  printf 'worktreeinclude: %s%s\n' "$head" "${joined%, }" >&2
}

# copy_included <worktree>: copy into the worktree each file of the main
# checkout that its .worktreeinclude lists and git ignores, by the rule Claude
# Code, the Codex app, and Conductor share for that file, so one list serves
# every tool. A file inside a folder git ignores whole, as node_modules/, is
# copied only when a list line starts with that folder. A file the worktree
# has already is kept. Only names are printed, and nothing here stops the
# script: the worktree is whole without the copies.
copy_included() {
  local wt="$1" list="$main/.worktreeinclude" f d line keep
  # Each array is read as ${a[@]+"${a[@]}"}: Bash 3.2, the macOS one, calls
  # an empty "${a[@]}" unbound under set -u.
  local dirs=() copied=() missing=() unignored=() failed=()
  [ -f "$list" ] || return 0
  while IFS= read -r d; do
    case "$d" in */) if git -C "$main" check-ignore -q -- "$d"; then dirs+=("$d"); fi ;; esac
  done < <(git -C "$main" ls-files -o -i --exclude-standard --directory)
  while IFS= read -r -d '' f; do
    git -C "$main" check-ignore -q -- "$f" || continue
    keep=1
    for d in ${dirs[@]+"${dirs[@]}"}; do
      case "$f" in "$d"*)
        keep=0
        while IFS= read -r line || [ -n "$line" ]; do
          case "${line#/}" in "$d"*) keep=1; break ;; esac
        done < "$list"
        break ;;
      esac
    done
    [ "$keep" -eq 1 ] || continue
    # -e is false for a dangling link; that link is the worktree's own, so keep it.
    [ ! -e "$wt/$f" ] && [ ! -L "$wt/$f" ] || continue
    # Written under a temp name and moved, so a cut-off copy never looks whole.
    if mkdir -p "$(dirname "$wt/$f")" && t="$(mktemp "$(dirname "$wt/$f")/.$(basename "$f").XXXXXX")" && tmps+=("$t") \
       && cp -p "$main/$f" "$t" 2>/dev/null && mv "$t" "$wt/$f"; then
      copied+=("$f")
    else
      failed+=("$f")
    fi
  done < <(git -C "$main" ls-files -z -o -i --exclude-from="$list")
  # A pattern may match nothing on purpose; only a plain path is named.
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in ''|'#'*|'!'*|*'*'*|*'?'*|*'['*) continue ;; esac
    line="${line#/}"
    if [ ! -e "$main/$line" ]; then
      missing+=("$line")
    elif ! git -C "$main" ls-files --error-unmatch -- "$line" >/dev/null 2>&1 && ! git -C "$main" check-ignore -q -- "$line"; then
      unignored+=("$line")
    fi
  done < "$list"
  names "copied " ${copied[@]+"${copied[@]}"}
  names "not in the main checkout, skipped: " ${missing[@]+"${missing[@]}"}
  names "not git-ignored, skipped: " ${unignored[@]+"${unignored[@]}"}
  names "could not copy, skipped: " ${failed[@]+"${failed[@]}"}
}

# stop_dirty <worktree>: stop, with the files named, on uncommitted changes.
stop_dirty() {
  local dirty
  dirty="$(git -C "$1" status --porcelain)"
  [ -z "$dirty" ] || die "dirty worktree at $1:"$'\n'"$dirty"
}

# A worktree on the branch already, in any folder: reused. The main
# checkout, which `worktrees` lists first, is never one.
listed="$(worktrees "$main")"
where="$(held_by "$listed" "$branch")"
if [ -n "$where" ]; then
  [ "$where" != "$(main_of "$listed")" ] || die "branch $branch is already checked out at $where"
  stop_dirty "$where"
  copy_included "$where"
  done_line "$where" reused existing
  exit 0
fi

if [ -n "$into" ]; then
  [ -f "$into/.git" ] && [ "$(common_dir "$into")" = "$(common_dir "$main")" ] || die "$into is not a worktree of $main"
  stop_dirty "$into"
elif [ -e "$dir" ]; then
  [ -f "$dir/.git" ] || die "$dir exists and is not a worktree"
  owner="$(common_dir "$dir")" || die "$dir is a worktree whose repo is gone"
  [ "$owner" = "$(common_dir "$main")" ] || die "$dir is a worktree of ${owner%/.git}, not $main"
  die "$dir is on '$(git -C "$dir" branch --show-current 2>/dev/null || true)', not '$branch'"
fi

from="$(branch_at "$main" "$branch")"
if [ "$from" = nowhere ]; then
  [ -n "$base" ] || die "branch $branch exists nowhere and no --base was given"
  from="base:$base"
fi
case "$from" in
  origin) git -C "$main" fetch --quiet origin "$branch" ;;
  base:*) git -C "$main" fetch --quiet origin "$base" || die "could not fetch origin/$base" ;;
esac

if [ -n "$into" ]; then
  case "$from" in
    local)  git -C "$into" switch --quiet "$branch" ;;
    origin) git -C "$into" switch --quiet --track -c "$branch" "origin/$branch" ;;
    base:*) git -C "$into" switch --quiet -c "$branch" "origin/$base" ;;
  esac
  copy_included "$into"
  done_line "$into" switched "$from"
  exit 0
fi

mkdir -p "$(dirname "$dir")"
case "$from" in
  local)  git -C "$main" worktree add --quiet "$dir" "$branch" ;;
  origin) git -C "$main" worktree add --quiet --track -b "$branch" "$dir" "origin/$branch" ;;
  base:*) git -C "$main" worktree add --quiet -b "$branch" "$dir" "origin/$base" ;;
esac
copy_included "$dir"
done_line "$dir" created "$from"
