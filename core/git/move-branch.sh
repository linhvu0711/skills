#!/usr/bin/env bash
# move-branch.sh: move one PR's branch onto a new base, the one way a branch
# is moved for a PR: ready-pr's restack.sh and a ship-stack Run's Catch-up
# pass share it.
#
#   move-branch.sh <checkout> <branch> <onto> <fork-point> <pr-url>
#
# It fetches <onto> and <branch>, checks origin/<branch> out detached in a
# temp worktree, and rebases it onto origin/<onto>, dropping the commits
# before the merge base of <fork-point> and the branch: <fork-point> is the
# old tip of the branch it sat on. It pushes with `--force-with-lease`
# against the branch's old tip, and a local branch of that name follows:
# `branch -f`, or `reset --keep` in the clean worktree that holds it when the
# push is done.
#
# Prints one line:
#   MOVED <pr-url> <old>..<new> onto <base>             (exit 0)
#   SKIP <pr-url>: cannot fetch <branch>                (exit 1)
#   SKIP <pr-url>: <branch> has <n> commit(s) not on origin
#   SKIP <pr-url>: worktree <path> has uncommitted changes
#   SKIP <pr-url>: cannot check out <branch>
#   SKIP <pr-url>: no commit in common with <onto>
#   SKIP <pr-url>: <branch> has merge commits; move it by hand
#   CLASH <pr-url>: <files>                             (the rebase is aborted)
#   SKIP <pr-url>: push refused: <git's last line>
# <old> and <new> are the branch's tips before and after, and <base> the tip
# of <onto> the rebase used, each a full SHA.
# A temp worktree git cannot remove prints `WARN <path>: <git's last line>`
# on stderr. A wrong command line prints the usage on stderr, exit 64.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$here/../die.sh"

[ $# -eq 5 ] || die_usage 'usage: move-branch.sh <checkout> <branch> <onto> <fork-point> <pr-url>'
wt="$1"; branch="$2"; onto="$3"; fork_point="$4"; url="$5"

g() { git -C "$wt" "$@"; }

# drop_tmp: remove the temp worktree, if one is held.
drop_tmp() {
  local err
  [ -n "$pwt" ] || return 0
  if ! err="$(g worktree remove --force "$pwt" 2>&1)"; then
    printf 'WARN %s: %s\n' "$pwt" "$(printf '%s\n' "$err" | tail -1)" >&2
  fi
  pwt=""
}

# rmdir, not rm -rf: a worktree git could not remove stays where its WARN points.
tmp="$(mktemp -d)"; pwt=""; trap 'drop_tmp; rmdir "$tmp" 2>/dev/null || true' EXIT

# stop <line>: print the line, exit 1.
stop() { printf '%s\n' "$1"; exit 1; }

g fetch -q origin "$onto" "$branch" 2>/dev/null || stop "SKIP $url: cannot fetch $branch"
old="$(g rev-parse "origin/$branch")"; base="$(g rev-parse "origin/$onto")"
if g show-ref -q --verify "refs/heads/$branch"; then
  n="$(g rev-list --count "origin/$branch..$branch")"
  [ "$n" -eq 0 ] || stop "SKIP $url: $branch has $n commit(s) not on origin"
fi
hold="$(bash "$here/checkout.sh" holder "$wt" "$branch")"
if [ -n "$hold" ] && [ -n "$(git -C "$hold" status --porcelain)" ]; then
  stop "SKIP $url: worktree $hold has uncommitted changes"
fi
g worktree add -q --detach "$tmp/wt" "origin/$branch" 2>/dev/null || stop "SKIP $url: cannot check out $branch"
pwt="$tmp/wt"
up="$(git -C "$pwt" merge-base "$fork_point" HEAD)" || stop "SKIP $url: no commit in common with $onto"
# A rebase drops merge commits, and with them any resolution made there.
[ "$(git -C "$pwt" rev-list --merges --count "$up..HEAD")" -eq 0 ] || stop "SKIP $url: $branch has merge commits; move it by hand"
if ! git -C "$pwt" rebase -q --onto "$base" "$up" >/dev/null 2>&1; then
  files="$(git -C "$pwt" diff --name-only --diff-filter=U | tr '\n' ',' | sed 's/,$//; s/,/, /g')"
  git -C "$pwt" rebase --abort
  stop "CLASH $url: $files"
fi
new="$(git -C "$pwt" rev-parse HEAD)"
if ! err="$(git -C "$pwt" push -q --force-with-lease="refs/heads/$branch:$old" origin "HEAD:refs/heads/$branch" 2>&1)"; then
  stop "SKIP $url: push refused: $(printf '%s\n' "$err" | tail -1)"
fi
drop_tmp
# Asked again: a T3 thread can switch its worktree to another branch while the
# rebase and the push run, and the reset would move that branch.
hold="$(bash "$here/checkout.sh" holder "$wt" "$branch")"
if [ -n "$hold" ]; then git -C "$hold" reset -q --keep "$new"
elif g show-ref -q --verify "refs/heads/$branch"; then g branch -f "$branch" "$new" >/dev/null
fi
printf 'MOVED %s %s..%s onto %s\n' "$url" "$old" "$new" "$base"
