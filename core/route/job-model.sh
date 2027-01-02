#!/usr/bin/env bash
# job-model.sh: the model and effort a main job runs on, and the one place
# that knows each job's tier. The Router asks it for a thread to start,
# ../launch/move-chat.md for a skill typed in a chat, and the orchestrator
# whether it knows a harness.
#
# Usage: job-model.sh <harness> <step>|audit-<name>|cut-agent-cost [--size XS|S|M|L|XL|XXL] [--difficulty easy|medium|hard]
#
# <harness> is the one the asking chat runs in: claude, codex, or
# antigravity. The job runs there, on the model of its tier in
# ../subagents/model-tiers.md, read through ../subagents/agents.sh:
#   grill, each audit skill, cut-agent-cost  tier 4
#   ship of a hard ticket                    tier 4
#   any other ship, triage, ready-pr, complete-task   tier 3
#
# A ship of size XS to M goes where the small-ship switch in that file says,
# at effort high for a hard ticket, else medium. With the switch `off` it
# runs as any other ship.
#
# Exit 0: one JSON line: tier, model, effort, and fallback. fallback is null,
# or, for work the switch sends, the tier's {model, effort} in <harness>, to
# run on when the switch's model cannot; null too when the two are the same.
# Exit 1: jq is not installed, the tier has no model in <harness>, or the
# switch line is bad: `stop: <why>` on stderr.
# Exit 64: a wrong command line, with the usage after the reason on stderr.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=labels.sh
. "$here/labels.sh"
. "$here/../die.sh"
usage="usage: job-model.sh <harness> $step_list|audit-<name>|cut-agent-cost [--size $size_list] [--difficulty $difficulty_list]"
small_sizes='XS|S|M'

command -v jq >/dev/null || die "jq is not installed"

[ $# -ge 2 ] || die_usage "$usage"
harness="$1"; step="$2"; shift 2
one_of "$step_list|audit-.+|cut-agent-cost" "$step" || die_usage "$usage" "step must be $(spelled "$step_list|audit-<name>|cut-agent-cost"), got: ${step:-nothing}"
size=""; level=""
while [ $# -gt 0 ]; do
  case "$1" in
    --size) one_of "$size_list" "${2:-}" || die_usage "$usage" "--size must be $(spelled "$size_list"), got: ${2:-nothing}"; size="$2"; shift 2 ;;
    --difficulty) one_of "$difficulty_list" "${2:-}" || die_usage "$usage" "--difficulty must be $(spelled "$difficulty_list"), got: ${2:-nothing}"; level="$2"; shift 2 ;;
    *) die_usage "$usage" "unexpected argument: $1" ;;
  esac
done

# tier_file <agents.sh args...>: what the tier file's reader prints, or a
# stop with its reason.
tier_file() {
  local got
  got="$(bash "$here/../subagents/agents.sh" "$@" 2>&1)" || die "$(head -1 <<<"$got" | sed 's/^stop: //')"
  printf '%s\n' "$got"
}

tier=3
if one_of "grill|audit-.+|cut-agent-cost" "$step" || { [ "$step" = ship ] && [ "$level" = hard ]; }; then tier=4; fi
got="$(tier_file model "$harness" "$tier")" || exit
read -r model effort <<<"$got"

fb_model=""; fb_effort=""
if [ "$step" = ship ] && one_of "$small_sizes" "$size"; then
  to="$(tier_file small-ship)" || exit
  if [ "$to" != off ]; then
    fb_model="$model"; fb_effort="$effort"
    model="${to#* }"; effort=medium
    [ "$level" != hard ] || effort=high
    if [ "$model $effort" = "$fb_model $fb_effort" ]; then fb_model=""; fi
  fi
fi

jq -cn --argjson tier "$tier" --arg model "$model" --arg effort "$effort" --arg fb_model "$fb_model" --arg fb_effort "$fb_effort" \
  '{tier: $tier, model: $model, effort: $effort,
    fallback: (if $fb_model == "" then null else {model: $fb_model, effort: $fb_effort} end)}'
