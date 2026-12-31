#!/usr/bin/env bash
# router.sh: the Router. It reads one issue and gives the step its next
# thread runs, on which model and effort, or no step and the reason. run-in-t3 and the
# orchestrator ask it; it never calls GitHub, so a caller that holds many
# issues reads them once and asks for each.
#
# Usage: router.sh [--harness claude|codex|antigravity] [--pick <step>] [--answer <word>] [--size XS|S|M|L|XL|XXL] [--total XS|S|M|L|XL|XXL|none] [--difficulty easy|medium|hard] [--model M] [--effort E] < <issue json>
#
# stdin: one issue in the shape GitHub's GraphQL API gives it, with its
# labels from the Label store as a list of names: number, state, labels
# [<name>], subIssues {nodes}, and
# closedByPullRequestsReferences {nodes {url state}}. The caller passes only
# the PRs it counts: the orchestrator leaves out the ones its own threads
# opened.
#
# --pick is a step the user named for this issue, a word of pick_list in
# labels.sh: it wins over every label, but not over a closed issue or an epic.
# --answer is the user's answer to a proposal, a word of route_list in
# labels.sh, and --size goes with --answer ship. An answer counts only when
# no label routes the issue: a label always wins. --difficulty is the level a
# caller rated and holds; a difficulty label wins over it. --model and
# --effort are the user's, and win over the job's own, which job-model.sh
# gives for --harness, the harness the asking chat runs in. A caller that asks
# only for the stage or the step names no harness, and gets a null model,
# effort, and fallback. --total is the size of the
# work a /ship thread runs, given by a caller that groups tickets; none means
# a ticket's size is unknown.
#
# The rows, the first that holds:
#   closed                      done      no step
#   has sub-issues              epic      no step: the caller routes its open ones
#   a pick                      picked    the picked step; ready-pr needs one open PR
#   manual and waiting          waiting   no step
#   manual                      task      /complete-task
#   one open PR                 pr        /ready-pr <that PR>; two or more: no step, a stop
#   bug                         bug       /triage
#   seed                        seed      /grill
#   a size label, ready-to-build ticket   /ship
#   an answer                   unlabeled the answer's step, if it has one
#   none of these               unlabeled no step: propose one
#
# Exit 0: one JSON line: stage, step, stop, model, model_from, effort,
# effort_from, reason, pr; fallback, size, and tier on a ship line only:
# fallback is null or the model and effort to run on when the model cannot,
# and tier is job-model.sh's; and
# rate: true, only then, for a sized ticket to ship that has no Difficulty
# and no set effort, so the caller rates it first. A null step has null model and effort. stop is
# true when a step should run and cannot, so the caller shows the reason as
# a wait: two or more open PRs, or a ready-pr pick or answer with no open PR.
# Exit 1: jq is not installed, or job-model.sh has no model for the job,
# `stop: <why>` on stderr.
# Exit 64: a wrong command line, or stdin that is not one issue, with the
# usage after the reason on stderr.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=labels.sh
. "$here/labels.sh"

. "$here/../die.sh"
usage="usage: router.sh [--harness claude|codex|antigravity] [--pick $pick_list] [--answer $route_list] [--size $size_list] [--total $size_list|none] [--difficulty $difficulty_list] [--model M] [--effort E] < <issue json>"

command -v jq >/dev/null || die "jq is not installed"

harness=""; pick=""; answer=""; size=""; total=""; given_level=""; set_model=""; set_effort=""
while [ $# -gt 0 ]; do
  case "$1" in
    --harness) [ -n "${2:-}" ] || die_usage "$usage" "--harness needs a name"; harness="$2"; shift 2 ;;
    --pick)
      one_of "$pick_list" "${2:-}" || die_usage "$usage" "--pick must be $(spelled "$pick_list"), got: ${2:-nothing}"
      pick="$2"; shift 2 ;;
    --answer)
      one_of "$route_list" "${2:-}" || die_usage "$usage" "--answer must be $(spelled "$route_list"), got: ${2:-nothing}"
      answer="$2"; shift 2 ;;
    --size)
      size="$(printf '%s' "${2:-}" | tr '[:lower:]' '[:upper:]')"
      one_of "$size_list" "$size" || die_usage "$usage" "--size must be $(spelled "$size_list"), got: ${2:-nothing}"
      shift 2 ;;
    --total)
      total="$(printf '%s' "${2:-}" | tr '[:upper:]' '[:lower:]')"
      [ "$total" = none ] || { total="$(printf '%s' "$total" | tr '[:lower:]' '[:upper:]')"; one_of "$size_list" "$total"; } \
        || die_usage "$usage" "--total must be $(spelled "$size_list|none"), got: ${2:-nothing}"
      shift 2 ;;
    --difficulty)
      one_of "$difficulty_list" "${2:-}" || die_usage "$usage" "--difficulty must be $(spelled "$difficulty_list"), got: ${2:-nothing}"
      given_level="$2"; shift 2 ;;
    --model) [ -n "${2:-}" ] || die_usage "$usage" "--model needs a name"; set_model="$2"; shift 2 ;;
    --effort)
      one_of "$effort_list" "${2:-}" || die_usage "$usage" "--effort must be $(spelled "$effort_list"), got: ${2:-nothing}"
      set_effort="$2"; shift 2 ;;
    *) die_usage "$usage" "unexpected argument: $1" ;;
  esac
done
[ "$answer" != ship ] || [ -n "$size" ] || die_usage "$usage" "--answer ship needs --size $size_list"
[ -z "$size" ] || [ "$answer" = ship ] || die_usage "$usage" "--size goes only with --answer ship"

issue="$(cat)"
jq -e 'type == "object" and has("number") and has("state")' <<<"$issue" >/dev/null 2>&1 \
  || die_usage "$usage" "stdin must be one issue as JSON"
number="$(jq -r .number <<<"$issue")"
labels="$(jq -r '(.labels // [])[] | ascii_downcase' <<<"$issue")"
has() { grep -qxF "$1" <<<"$labels"; }
read -r kind label_size <<<"$(issue_kind "$issue")"
level="$(difficulty_of "$issue")"
case "$total" in
  "") ship_size="${label_size:-$size}" ;;
  none) ship_size="" ;;
  *) ship_size="$total" ;;
esac
[ -n "$level" ] || level="$given_level"
prs="$(jq -r '(.closedByPullRequestsReferences.nodes // [])[] | select(.state == "OPEN") | .url' <<<"$issue")"
pr_count="$(jq '[(.closedByPullRequestsReferences.nodes // [])[] | select(.state == "OPEN")] | length' <<<"$issue")"

# job_for <step>: job-model.sh's line for the step, at the ship's size and
# the ticket's Difficulty.
job_for() {
  bash "$here/job-model.sh" "$harness" "$1" ${ship_size:+--size "$ship_size"} ${level:+--difficulty "$level"}
}

# out <stage> <step> <reason> [stop] [pr]: the line, with the model and
# effort for a step. A model the user named has no fallback, and an effort
# they named goes on the fallback too.
out() {
  local job=null rate=false
  if [ -n "$2" ] && [ -n "$harness" ]; then job="$(job_for "$2")" || exit; fi
  if [ "$1" = ticket ] && [ "$2" = ship ] && [ -n "$label_size" ] && [ -z "$level" ] && [ -z "$set_effort" ]; then rate=true; fi
  jq -cn --arg stage "$1" --arg step "$2" --arg reason "$3" --arg stop "${4:-false}" --arg pr "${5:-}" \
    --argjson job "$job" --arg set_model "$set_model" --arg set_effort "$set_effort" --arg ship_size "$ship_size" \
    --argjson rate "$rate" \
    'def n: if . == "" then null else . end;
     def pick($set; $own): if $step == "" then [null, null] elif $set != "" then [$set, "set"]
       elif $own == null then [null, null] else [$own, "default"] end;
     pick($set_model; $job.model) as [$model, $model_from] | pick($set_effort; $job.effort) as [$effort, $effort_from]
     | {stage: $stage, step: ($step | n), stop: ($stop == "true"), model: $model, model_from: $model_from,
      effort: $effort, effort_from: $effort_from, reason: $reason, pr: ($pr | n)}
     + (if $step == "ship" then {fallback: (if $set_model != "" or $job.fallback == null then null else $job.fallback | .effort = pick($set_effort; .effort)[0] end),
          size: ($ship_size | n), tier: $job.tier} else {} end)
     + (if $rate then {rate: true} else {} end)'
  exit 0
}

[ "$(jq -r .state <<<"$issue")" != CLOSED ] || out done "" closed
[ "$(jq '(.subIssues.nodes // []) | length' <<<"$issue")" -eq 0 ] || out epic "" "has sub-issues: the caller routes its open ones"
case "$pick" in
  triage|grill) out picked "$pick" "you picked /$pick" ;;
  ready-pr)
    if [ "$pr_count" -eq 1 ]; then out picked ready-pr "you picked /ready-pr: open PR $prs" false "$prs"; fi
    if [ "$pr_count" -gt 1 ]; then out picked "" "#$number has $pr_count open PRs: $(tr '\n' ' ' <<<"$prs" | sed 's/ $//')" true; fi
    out picked "" "#$number has no open PR" true ;;
esac
if [ "$kind" = task ]; then
  if has waiting; then out waiting "" "a task that waits outside"; fi
  out task complete-task manual
fi
if [ "$pr_count" -eq 1 ]; then out pr ready-pr "open PR $prs" false "$prs"; fi
if [ "$pr_count" -gt 1 ]; then out pr "" "#$number has $pr_count open PRs: $(tr '\n' ' ' <<<"$prs" | sed 's/ $//')" true; fi
case "$kind" in
  bug) out bug triage bug ;;
  seed) out seed grill seed ;;
  ticket)
    if has ready-to-build; then out ticket ship ready-to-build; fi
    out ticket ship "size ${ship_size:-unknown}" ;;
esac
case "$answer" in
  grill|triage) out unlabeled "$answer" "answer $answer" ;;
  ship) out unlabeled ship "answer ship, size ${ship_size:-unknown}" ;;
  ready-pr) out unlabeled "" "#$number has no open PR" true ;;
  task) out unlabeled "" "answer task: yours" ;;
  close) out unlabeled "" "answer close: yours to close" ;;
  cut) out unlabeled "" "answer cut: cut it with /file-epic" ;;
esac
out unlabeled "" "no label picks a step: propose one"
