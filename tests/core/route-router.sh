# route-router.sh: the cases for the core's route/router.sh, the Router
# that run-in-t3 and the orchestrator ask for each issue's step. tests/run.sh
# sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

RT="$here/../../core/route/router.sh"

# PR nodes as GitHub gives them.
pr80='{"url":"https://github.com/acme/app/pull/80","state":"OPEN"}'
pr81='{"url":"https://github.com/acme/app/pull/81","state":"OPEN"}'

# rr_go <labels-json> [state] [subs-json] [prs-json] [-- flags...]: the
# Router on issue #42 of acme/app with these labels, open, with no
# sub-issues and no PRs unless given, asked from Claude Code, on the test
# tier file or the one TIERS names.
rr_go() {
  local pos=() json
  while [ $# -gt 0 ] && [ "$1" != -- ]; do pos+=("$1"); shift; done
  [ $# -eq 0 ] || shift
  local labels="${pos[0]}" state="${pos[1]:-OPEN}" subs="${pos[2]:-[]}" prs="${pos[3]:-[]}"
  json="$(jq -cn --argjson l "$labels" --arg s "$state" --argjson u "$subs" --argjson p "$prs" \
    '{number: 42, state: $s, labels: $l, subIssues: {nodes: $u},
      closedByPullRequestsReferences: {nodes: $p}}')"
  T="$(cd "$(mktemp -d)" && pwd -P)"
  run env MODEL_TIERS="${TIERS:-$tests_dir/fixtures/model-tiers.md}" bash "$RT" --harness claude "$@" <<<"$json"
}

t_rr_closed_first() {
  # Given: a closed seed
  # When
  rr_go '["seed"]' CLOSED
  # Then
  eq exit 0 "$code"
  eq stdout '{"stage":"done","step":null,"stop":false,"model":null,"model_from":null,"effort":null,"effort_from":null,"reason":"closed","pr":null}' "$out"
}

t_rr_epic() {
  # Given: an L ticket with an open sub-issue
  # When
  rr_go '["size/L"]' OPEN '[{"number":43,"state":"OPEN"}]'
  # Then
  has stdout '"stage":"epic","step":null' "$out"
  has stdout '"reason":"has sub-issues: the caller routes its open ones"' "$out"
}

t_rr_waiting_task() {
  # Given: a task that waits outside
  # When
  rr_go '["manual","waiting"]'
  # Then
  has stdout '"stage":"waiting","step":null' "$out"
  has stdout '"reason":"a task that waits outside"' "$out"
}

t_rr_task() {
  # Given: a task
  # When
  rr_go '["manual"]'
  # Then
  eq stdout '{"stage":"task","step":"complete-task","stop":false,"model":"claude-opus-5-5","model_from":"default","effort":"high","effort_from":"default","reason":"manual","pr":null}' "$out"
}

t_rr_bug() {
  # Given: a bug with a size label
  # When
  rr_go '["bug","size/S"]'
  # Then
  has stdout '"stage":"bug","step":"triage","stop":false,"model":"claude-opus-5-5","model_from":"default","effort":"high"' "$out"
  has stdout '"reason":"bug"' "$out"
}

t_rr_seed() {
  # Given: a seed, its label in capitals
  # When
  rr_go '["Seed"]'
  # Then
  has stdout '"stage":"seed","step":"grill"' "$out"
  has stdout '"model":"claude-fable-5-2","model_from":"default","effort":"high"' "$out"
}

t_rr_xxl_ships() {
  # Given: issue #42, open, labels size/XXL and ready-to-build
  # When
  rr_go '["size/XXL","ready-to-build"]'
  # Then
  has stdout '"stage":"ticket","step":"ship"' "$out"
}

t_rr_ship_efforts() {
  # Given: five tickets, each a size label and one or two difficulty labels
  local labs lines=""
  for labs in '["size/S","difficulty/easy"]' '["size/XS","Difficulty/Medium"]' '["size/L","difficulty/hard"]' \
    '["size/XXL","difficulty/easy"]' '["size/S","difficulty/easy","difficulty/hard"]'; do
    # When
    rr_go "$labs"
    lines="$lines${lines:+ · }$(jq -r '"\(.step) \(.model) \(.effort) \(.fallback.effort // "none")"' <<<"$out")"
  done
  # Then
  eq lines "ship gemini-4-neon medium high · ship gemini-4-neon medium high · ship claude-fable-5-2 high none · ship claude-opus-5-5 high none · ship gemini-4-neon high high" "$lines"
}

t_rr_ready_to_build() {
  # Given: labels ready-to-build, size/XS, difficulty/hard
  # When
  rr_go '["ready-to-build","size/XS","difficulty/hard"]'
  # Then
  has stdout '"model":"gemini-4-neon","model_from":"default","effort":"high"' "$out"
}

t_rr_rate() {
  # Given: label size/S alone
  # When
  rr_go '["size/S"]'
  # Then
  has stdout '"effort":"medium"' "$out"
  has stdout '"size":"S","tier":3,"rate":true}' "$out"
}

t_rr_set_effort_not_rated() {
  # Given: label size/S alone
  # When
  rr_go '["size/S"]' -- --effort low
  # Then
  has stdout '"effort":"low","effort_from":"set"' "$out"
  lacks stdout '"rate"' "$out"
}

t_rr_unlabeled() {
  # Given: no label that picks a step
  # When
  rr_go '["p1"]'
  # Then
  eq stdout '{"stage":"unlabeled","step":null,"stop":false,"model":null,"model_from":null,"effort":null,"effort_from":null,"reason":"no label picks a step: propose one","pr":null}' "$out"
}

t_rr_answer_routes() {
  # Given: an unlabeled issue answered ship at size M
  # When
  rr_go '["p1"]' -- --answer ship --size m
  # Then
  has stdout '"stage":"unlabeled","step":"ship"' "$out"
  has stdout '"model":"gemini-4-neon","model_from":"default","effort":"medium"' "$out"
  has stdout '"reason":"answer ship, size M"' "$out"
}

t_rr_cut_answer() {
  # Given: issue #42, open, no label
  # When
  rr_go '[]' -- --answer cut
  # Then
  eq stdout '{"stage":"unlabeled","step":null,"stop":false,"model":null,"model_from":null,"effort":null,"effort_from":null,"reason":"answer cut: cut it with /file-epic","pr":null}' "$out"
}

t_rr_close_answer() {
  # Given: an unlabeled issue answered close
  # When
  rr_go '["p1"]' -- --answer close
  # Then
  has stdout '"stage":"unlabeled","step":null,"stop":false' "$out"
  has stdout '"reason":"answer close: yours to close"' "$out"
}

t_rr_pick_beats_label() {
  # Given: an S ticket the user picked triage for
  # When
  rr_go '["size/S"]' -- --pick triage
  # Then
  has stdout '"stage":"picked","step":"triage","stop":false,"model":"claude-opus-5-5","model_from":"default","effort":"high"' "$out"
  has stdout '"reason":"you picked /triage"' "$out"
}

t_rr_pick_ready_pr() {
  # Given: a bug with open PR #80, the user picked ready-pr
  # When
  rr_go '["bug"]' OPEN '[]' "[$pr80]" -- --pick ready-pr
  # Then
  has stdout '"stage":"picked","step":"ready-pr","stop":false' "$out"
  has stdout '"effort":"high"' "$out"
  has stdout '"pr":"https://github.com/acme/app/pull/80"' "$out"
}

t_rr_named_model_effort() {
  # Given: an S ticket rated hard, a model and an effort named
  # When
  rr_go '["size/S","difficulty/hard"]' -- --model sonnet --effort low
  # Then
  has stdout '"model":"sonnet","model_from":"set","effort":"low","effort_from":"set"' "$out"
}

t_rr_switch_off() {
  # Given: the test tier file with the small-ship switch off, and an easy S ticket
  sed 's/^Small-ship switch: .*/Small-ship switch: off/' "$tests_dir/fixtures/model-tiers.md" > "$PWD/tiers.md"
  # When
  TIERS="$PWD/tiers.md" rr_go '["size/S","difficulty/easy"]'
  # Then
  eq line "ship claude-opus-5-5 high null" "$(jq -r '"\(.step) \(.model) \(.effort) \(.fallback)"' <<<"$out")"
}

cases=(
  "closed comes first|t_rr_closed_first"
  "an epic gets no step|t_rr_epic"
  "a waiting task gets no step|t_rr_waiting_task"
  "a task starts complete-task|t_rr_task"
  "a bug starts triage|t_rr_bug"
  "a seed starts grill|t_rr_seed"
  "an XXL ticket ships|t_rr_xxl_ships"
  "ship model and effort by size and difficulty|t_rr_ship_efforts"
  "the switch off keeps small work in the harness|t_rr_switch_off"
  "ready-to-build keeps the difficulty effort|t_rr_ready_to_build"
  "an unrated ticket asks to be rated|t_rr_rate"
  "a set effort is not rated|t_rr_set_effort_not_rated"
  "no label needs a proposal|t_rr_unlabeled"
  "an answer routes an unlabeled issue|t_rr_answer_routes"
  "a close answer starts nothing|t_rr_close_answer"
  "a cut answer starts nothing|t_rr_cut_answer"
  "a pick beats the labels|t_rr_pick_beats_label"
  "a ready-pr pick takes the one open PR|t_rr_pick_ready_pr"
  "a named model and effort win|t_rr_named_model_effort"
)
