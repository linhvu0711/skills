#!/usr/bin/env bash
# restack.sh: keep the PRs stacked on a branch on its tip after a force push.
#
#   restack.sh <owner/repo> <checkout> <branch> <old-sha> [--own <n>[,<n>...]]
#
# Run after the push; <old-sha> is <branch>'s tip before it. It lists every
# open PR whose base is <branch>, then the PRs on each of their heads, depth
# first, a parent before its children and siblings by number. A fork PR's head
# is not walked, and a head already listed is not walked again. More than 100
# open PRs on one branch is a stop, not a short list.
#
# Then each PR, in that order, is moved by core/git/move-branch.sh: rebased
# in its own temp worktree of
# origin/<head> onto origin/<base>, dropping the commits its base had before
# (`--onto`, from the merge base with the base's old tip), and pushed with
# `--force-with-lease` against its own old tip. A local branch of that name
# follows: `branch -f`, or `reset --keep` in the clean worktree that holds it.
# One line per PR: `MOVED <url> <old>..<new> onto <base>`, full SHAs, or the stop and its reason:
#   SKIP <url>: fork PR, not mine
#   SKIP <url>: <base> was not moved
#   SKIP <url>: cannot fetch <head>
#   SKIP <url>: <head> has <n> commit(s) not on origin
#   SKIP <url>: worktree <path> has uncommitted changes
#   SKIP <url>: cannot check out <head>
#   SKIP <url>: no commit in common with <base>
#   SKIP <url>: <head> has merge commits; move it by hand
#   CLASH <url>: <files>              (the rebase is aborted)
#   SKIP <url>: push refused: <git's last line>
# then `LEFT <url>` for each PR after a stop. Last line `RESTACK=moved <n>`
# (exit 0) or `RESTACK=stopped` (exit 1). Nothing after a stop is pushed. No
# PR on <branch>: `RESTACK=moved 0`.
# A temp worktree git cannot remove prints `WARN <path>: <git's last line>` on
# stderr, and the move goes on.
# --own: the numbers of the PRs the caller owns. Each other PR, and each PR
# stacked on a left one, prints `LEFT <url>` and is not pushed; the move goes
# on with the next PR, and this is no stop. Without it, every PR is owned.
# A wrong command line prints the usage on stderr, exit 64.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$here/../../../core/die.sh"

usage='usage: restack.sh <owner/repo> <checkout> <branch> <old-sha> [--own <n>[,<n>...]]'
core="$here/../../../core"
. "$here/../../../core/github/gh.sh"

# children <branch>: the open PRs on <branch>, one line each, by number.
children() {
  local json
  gh_or_stop pr list --repo "$repo" --base "$1" --state open --limit 101 \
    --json number,baseRefName,headRefName,url,isCrossRepository
  json="$out"
  [ "$(jq length <<<"$json")" -le 100 ] \
    || die "more than 100 open PRs on $1; restack lists at most 100"
  jq -r 'sort_by(.number)[] | "\(.number) \(.baseRefName) \(.headRefName) \(.url) fork=\(.isCrossRepository)"' <<<"$json"
}

# walk <branch>: add the PRs on <branch>, and theirs, to `stack`.
walk() {
  local kids line head fork
  kids="$(children "$1")"
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    read -r _ _ head _ fork <<<"$line"
    # A fork's head names a branch in another repo, so it marks nothing seen.
    [ "$fork" = "fork=false" ] || { stack+=("$line"); continue; }
    case "$seen" in *" $head "*) continue ;; esac
    seen="$seen$head "; stack+=("$line")
    walk "$head"
  done <<<"$kids"
}

g() { git -C "$wt" "$@"; }

# old_of <branch>: its tip before this run moved it.
old_of() {
  local i
  for i in "${!olds_b[@]}"; do
    [ "${olds_b[$i]}" = "$1" ] && { printf '%s' "${olds_s[$i]}"; return 0; }
  done
  return 1
}

# move_one: move the PR in base, head, url, fork. Sets `result`; 1 is a stop.
move_one() {
  local parent_old child_old
  [ "$fork" = "fork=false" ] || { result="SKIP $url: fork PR, not mine"; return 1; }
  parent_old="$(old_of "$base")" || { result="SKIP $url: $base was not moved"; return 1; }
  # The old tip, read before the move: a PR stacked on this one finds its
  # fork point from it.
  g fetch -q origin "$head" 2>/dev/null || { result="SKIP $url: cannot fetch $head"; return 1; }
  child_old="$(g rev-parse "origin/$head")"
  result="$(bash "$core/git/move-branch.sh" "$wt" "$head" "$base" "$parent_old" "$url")" || return 1
  olds_b+=("$head"); olds_s+=("$child_old")
}

own=""
if [ $# -eq 6 ] && [ "$5" = --own ]; then own=",$6,"
elif [ $# -ne 4 ]; then die_usage "$usage"
fi
repo="$1"; wt="$2"; seen=" $3 "; stack=()
walk "$3"
olds_b=("$3"); olds_s=("$4"); left=" "
moved=0; stopped=0
for line in ${stack[@]+"${stack[@]}"}; do
  read -r num base head url fork <<<"$line"
  if [ "$stopped" -eq 1 ]; then printf 'LEFT %s\n' "$url"; continue; fi
  mine=1
  case "$left" in *" $base "*) mine=0 ;; esac
  if [ -n "$own" ]; then case "$own" in *",$num,"*) ;; *) mine=0 ;; esac; fi
  if [ "$mine" -eq 0 ]; then
    # A fork's head names a branch in another repo, as in walk.
    [ "$fork" != "fork=false" ] || left="$left$head "
    printf 'LEFT %s\n' "$url"; continue
  fi
  if move_one; then moved=$((moved + 1)); else stopped=1; fi
  printf '%s\n' "$result"
done
[ "$stopped" -eq 0 ] || { echo 'RESTACK=stopped'; exit 1; }
printf 'RESTACK=moved %s\n' "$moved"
