# answer-label.sh: the cases for the core's route/answer-label.sh, the label
# writer that run-in-t3 and the orchestrator write a yes to a Proposal with,
# seen through the Label store and the fake gh. tests/run.sh sources this
# file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

AL="$here/../../../core/route/answer-label.sh"
AL_STORE="$here/../../../core/github/label_store.py"

# al_go <labels-json> <answer> [flags...]: the writer on issue #16 of
# acme/app, open, with these labels, no sub-issues, and no PRs.
al_go() {
  local labels="$1" json; shift
  json="$(jq -cn --argjson l "$labels" \
    '{number: 16, state: "OPEN", labels: $l, subIssues: {nodes: []},
      closedByPullRequestsReferences: {nodes: []}}')"
  run bash "$AL" acme/app "$@" <<<"$json"
}

# al_store: #16's labels in the store, as show prints them.
al_store() { python3 "$AL_STORE" show acme/app 16; }

t_al_yes_twice_writes_once() {
  # Given: #16 with no label
  T="$(cd "$(mktemp -d)" && pwd -P)"; fake_gh; fake_labels acme/app 16
  # When: the yes is written twice, the second time with the store's label
  al_go '[]' triage; first="$(jq -c .wrote <<<"$out")"
  al_go '["bug"]' triage
  # Then
  eq "wrote and store" 'true false|{"16":["bug"]}' "$first $(jq -c .wrote <<<"$out")|$(al_store)"
}

t_al_routed_not_labeled() {
  # Given: #16 holds size/M
  T="$(cd "$(mktemp -d)" && pwd -P)"; fake_gh; fake_labels acme/app 16 size/M
  # When
  al_go '["size/M"]' triage
  # Then
  eq "answer and store" '{"wrote":false,"label":"bug"}|{"16":["size/M"]}' "$(jq -c '{wrote, label}' <<<"$out")|$(al_store)"
}

t_al_answer_labels() {
  # Given: #16 with no label
  T="$(cd "$(mktemp -d)" && pwd -P)"; fake_gh; fake_labels acme/app 16
  local a got="" sep=""
  for a in triage grill task "ship --size M" close; do
    # When
    # shellcheck disable=SC2086 # the answer and its flags, as words
    al_go '[]' $a
    got="$got$sep$(jq -r '.label // "none"' <<<"$out")"; sep=,
  done
  # Then
  eq labels "bug,seed,manual,size/M,none" "$got"
  eq "label writes to GitHub" "" "$(cat "$FAKE_GH"/*.args | grep -E 'label create|--label|--add-label|--remove-label' || true)"
}

t_al_store_unwritable() {
  # Given: #16 with no label, then the store cut off mid-file
  T="$(cd "$(mktemp -d)" && pwd -P)"; fake_gh; fake_labels acme/app 16
  printf '{"acme/app": ' > "$T/labels.json"
  # When
  al_go '[]' triage
  # Then
  eq wrote false "$(jq -r .wrote <<<"$out")"
  has line "$T/labels.json" "$(jq -r .line <<<"$out")"
  eq store '{"acme/app": ' "$(cat "$T/labels.json")"
}

t_al_remove_old() {
  # Given: #16 holds seed, the label of an earlier answer
  T="$(cd "$(mktemp -d)" && pwd -P)"; fake_gh; fake_labels acme/app 16 seed
  # When
  al_go '["seed"]' triage --remove seed
  # Then
  eq "wrote, label, and store" 'true|bug|{"16":["bug"]}' "$(jq -r '"\(.wrote)|\(.label)"' <<<"$out")|$(al_store)"
}

cases=(
  "a yes written twice writes the store once|t_al_yes_twice_writes_once"
  "a yes on an issue its labels route writes nothing|t_al_routed_not_labeled"
  "each answer gets its label|t_al_answer_labels"
  "a store that cannot be written leaves the label unwritten|t_al_store_unwritable"
  "an answer takes the old label off|t_al_remove_old"
)
