#!/usr/bin/env bash
# line.sh: the launch line for one thread: the checkout it runs in and its
# first message. The orchestrator asks it after the Router picked the step;
# launch-t3.md then starts the thread from the line.
#
# Usage: line.sh <issue-url> <step> [#n ...] [on <pr|branch>] [--mode review|ready|merge] [--pr <pr-url>] [--place <command>]
#        line.sh <owner/repo> <step> --text <file> [--mode review|ready|merge]
#
# <step> is ship, triage, grill, ready-pr, or complete-task. --mode is
# /ship's ship mode; with none, the /ship thread picks it. complete-task
# takes --mode ready alone: its thread waits for go; with none, it starts at
# once. ready-pr needs
# --pr, the open PR that closes the issue. Only ship takes more words, in
# /ship's forms: #n adds a ticket after <issue-url>, the tickets under that
# epic or a set after that first ticket, and `on <pr|branch>` names the PR's
# base: that PR's branch, or that branch. --place, with ship alone, ends
# the message with /ship's place command form, ` --place '<command>'`.
# --text starts work that has no issue: the file holds the problem or the
# idea, which is the target word for word. Its step is ship, triage, or grill.
#
# Exit 0: one JSON line: path, worktree, command, mode, slash_command, message.
# worktree is null, or, for ready-pr, the folder of the worktree that holds the
# PR's branch, when that is not the main checkout.
# slash_command is the step as a report names it, with its ship mode or
# --ready, as `/ship --merge`; message is the same words with `$`, T3 Code's
# mark for a skill, in place of `/`, then ` --here` for ship, a space, and
# the target, as `$ship --merge --here #42` or `$ship --here #70 #12 #14`;
# --here keeps the thread from moving to another model. The target is a
# number when gh in the checkout names the issue's repo, else the URL, or
# the text.
# Exit 1: a CLI it needs is not installed. Exit 3: no checkout of the repo on
# this machine. Each has its reason as the last `stop:` line on stderr. Exit
# 64: a wrong command line, with the usage after the reason.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=../route/labels.sh
. "$here/../route/labels.sh"
. "$here/../github/gh.sh"
. "$here/on.sh"
. "$here/../die.sh"
step_list='ship|triage|grill|ready-pr|complete-task'
usage="usage: line.sh <issue-url> $step_list [#n ...] [on <pr|branch>] [--mode $ship_mode_list] [--pr <pr-url>] [--place <command>]
       line.sh <owner/repo> $text_list --text <file> [--mode $ship_mode_list]"
lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

for c in git gh jq; do command -v "$c" >/dev/null || die "$c is not installed"; done

args=(); mode=""; pr_url=""; place=""; text=""
while [ $# -gt 0 ]; do
  case "$1" in
    --mode)
      one_of "$ship_mode_list" "${2:-}" || die_usage "$usage" "--mode must be $(spelled "$ship_mode_list"), got: ${2:-nothing}"
      mode="$2"; shift 2 ;;
    --pr) [ -n "${2:-}" ] || die_usage "$usage" "--pr needs a PR URL"; pr_url="$2"; shift 2 ;;
    --place)
      [ -n "${2:-}" ] || die_usage "$usage" "--place needs a command"
      # The message quotes the command in single quotes.
      [[ "$2" != *"'"* ]] || die_usage "$usage" "--place cannot hold a single quote"
      place="$2"; shift 2 ;;
    --text)
      text="$(cat -- "${2:-}" 2>/dev/null)" && [ -n "$text" ] || die_usage "$usage" "--text needs a file that holds the text, got: ${2:-nothing}"
      shift 2 ;;
    -*) die_usage "$usage" "unexpected argument: $1" ;;
    *) args+=("$1"); shift ;;
  esac
done
[ "${#args[@]}" -ge 2 ] || die_usage "$usage"
step="${args[1]}"
if [ -n "$text" ]; then
  slug="${args[0]}"
  one_of "$text_list" "$step" || die_usage "$usage" "a text starts $(spelled "$text_list"), got: $step"
  [ "${#args[@]}" -eq 2 ] && [ -z "$pr_url$place" ] || die_usage "$usage" "--text takes a repo, a step, and --mode alone"
else
  issue_url="${args[0]}"
  [[ "$issue_url" =~ ^https://github\.com/([^/]+)/([^/]+)/issues/([0-9]+)/?$ ]] \
    || die_usage "$usage" "first argument must be a GitHub issue URL, got: $issue_url"
  slug="${BASH_REMATCH[1]}/${BASH_REMATCH[2]}"; number="${BASH_REMATCH[3]}"
fi
one_of "$step_list" "$step" || die_usage "$usage" "step must be $(spelled "$step_list"), got: $step"
[ -z "$mode" ] || [ "$step" = ship ] || { [ "$step" = complete-task ] && [ "$mode" = ready ]; } \
  || die_usage "$usage" "--mode goes only with ship, or as ready with complete-task"
[ "$step" != ready-pr ] || [ -n "$pr_url" ] || die_usage "$usage" "ready-pr needs --pr <pr-url>"
[ -z "$place" ] || [ "$step" = ship ] || die_usage "$usage" "--place goes only with ship"

# /ship's extra words: tickets after the first, or the base named with on.
tickets=(); on_url_rest=""; on_num_rest=""
i=2
while [ "$i" -lt "${#args[@]}" ]; do
  [ "$step" = ship ] || die_usage "$usage" "#n and on go only with ship"
  a="${args[$i]}"
  if [ "$a" = on ]; then
    value="${args[$((i+1))]:-}"
    on_base "$slug" "$value" || die_usage "$usage" "on needs a PR number, a PR URL in $slug, or a branch name, got: ${value:-nothing}"
    if [ -n "$ON_PR" ]; then
      on_url_rest=" on https://github.com/$slug/pull/$ON_PR"; on_num_rest=" on #$ON_PR"
    else
      on_url_rest=" on $ON_BRANCH"; on_num_rest=" on $ON_BRANCH"
    fi
    i=$((i+2))
  elif [[ "$a" =~ ^#?([0-9]+)$ ]]; then
    tickets+=("${BASH_REMATCH[1]}"); i=$((i+1))
  else
    die_usage "$usage" "unexpected argument: $a"
  fi
done
[ -z "$on_num_rest" ] || [ "${#tickets[@]}" -eq 0 ] || die_usage "$usage" "on takes one issue"

# The checkout resolver finds the main checkout; its stop line is ours.
found="$(bash "$here/../git/checkout.sh" main "$slug")" || exit
path="${found#* MAIN=}"

# pr_worktree: the folder of the worktree that holds the PR's branch. Nothing
# when only the main checkout holds it, when gh cannot read the PR, and for a
# fork's PR, whose branch can share its name with one here.
pr_worktree() {
  local head held
  gh_out pr view "$pr_url" --json headRefName,isCrossRepository || return 0
  head="$(jq -r 'select(.isCrossRepository | not) | .headRefName' <<<"$out")"
  [ -n "$head" ] || return 0
  held="$(bash "$here/../git/checkout.sh" holder "$path" "$head")"
  # The main checkout's .git is a folder.
  if [ -f "$held/.git" ]; then printf '%s' "$held"; fi
}

pr_here=""; worktree=""
if [ -n "$pr_url" ] && [ "$(lower "${pr_url%/pull/*}")" = "$(lower "https://github.com/$slug")" ]; then pr_here=1; fi
if [ "$step" = ready-pr ] && [ -n "$pr_here" ]; then worktree="$(pr_worktree)"; fi

if [ -n "$text" ]; then
  target="$text"
else
  # The thread runs in that checkout, and a skill reads a number as an issue
  # of the repo gh sees there. A fork clone can make gh see its upstream, so
  # the URLs stay unless gh there names this repo.
  target="${pr_url:-$issue_url}"
  url_rest=""; num_rest=""
  for t in ${tickets[@]+"${tickets[@]}"}; do url_rest="$url_rest #$t"; num_rest="$num_rest #$t"; done
  [ -z "$on_num_rest" ] || { url_rest="$on_url_rest"; num_rest="$on_num_rest"; }
  [ -n "$pr_url" ] || target="$target$url_rest"
  here_repo="$(cd "$path" && gh_out repo view --json nameWithOwner -q .nameWithOwner && printf '%s' "$out")" || here_repo=""
  if [ "$(lower "$here_repo")" = "$(lower "$slug")" ]; then
    if [ -n "$pr_url" ]; then
      # A PR in another repo keeps its URL: a bare number would name a PR here.
      [ -z "$pr_here" ] || target="#$(basename "$pr_url")"
    else
      target="#$number$num_rest"
    fi
  fi
fi

[ -z "$place" ] || target="$target --place '$place'"

jq -cn --arg path "$path" --arg worktree "$worktree" --arg command "$step" --arg mode "$mode" --arg target "$target" \
  '($command + (if $mode != "" then " --\($mode)" else "" end)) as $words
   | (if $command == "ship" then "\($words) --here" else $words end) as $head
   | {path: $path, worktree: (if $worktree == "" then null else $worktree end), command: $command, mode: $mode, slash_command: "/\($words)", message: "$\($head) \($target)"}'
