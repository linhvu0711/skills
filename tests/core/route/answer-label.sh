# answer-label.sh: the cases for the core's route/answer-label.sh, the label
# writer that run-in-t3 and the orchestrator write a yes to a Proposal with,
# seen through the fake gh. tests/run.sh sources this file after lib.sh and
# runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

AL="$here/../../../core/route/answer-label.sh"

# al_go <labels-json> <answer> [flags...]: the writer on issue #16 of
# acme/app, open, with these labels, no sub-issues, and no PRs.
al_go() {
  local labels="$1" json; shift
  json="$(jq -cn --argjson l "$labels" \
    '{number: 16, state: "OPEN", labels: {nodes: [$l[] | {name: .}]}, subIssues: {nodes: []},
      closedByPullRequestsReferences: {nodes: []}}')"
  run env GH_ISSUE_STORE="$T/conv.json" bash "$AL" acme/app "$@" <<<"$json"
}

# al_repo <labels>: a fresh T and the fake gh, whose label list of acme/app
# is the JSON array <labels> and whose issue edit succeeds.
al_repo() {
  T="$(cd "$(mktemp -d)" && pwd -P)"
  fake_gh
  printf '%s\n' "$1" > "$FAKE_GH/label-list.json"
  : > "$FAKE_GH/issue-edit.json"
}

# al_save: the size map of acme/app saved at $T/conv.json, S as `Size: Small`.
al_save() {
  GH_ISSUE_STORE="$T/conv.json" python3 "$here/../../../core/github/issue_conventions.py" set acme/app --style bracket \
    --xs XS --s 'Size: Small' --m M --l L --xl XL --xxl XXL >/dev/null
}

t_al_yes_twice_writes_once() {
  # Given: #16 with no label; after run 1's edit GitHub shows it labeled bug
  T="$(cd "$(mktemp -d)" && pwd -P)"; fake_gh; : > "$FAKE_GH/issue-edit.json"
  # When: the yes is written twice
  al_go '[]' triage; first="$(jq -c .wrote <<<"$out")"
  al_go '["bug"]' triage
  # Then
  eq wrote "true false" "$first $(jq -c .wrote <<<"$out")"
  eq "issue edit args" 'issue edit 16 --repo acme/app --add-label "bug"' "$(cat "$FAKE_GH/issue-edit.args")"
}

t_al_routed_not_labeled() {
  # Given: #16 holds size/M
  T="$(cd "$(mktemp -d)" && pwd -P)"; fake_gh; : > "$FAKE_GH/issue-edit.json"
  # When
  al_go '["size/M"]' triage
  # Then
  eq answer '{"wrote":false,"label":"bug"}' "$(jq -c '{wrote, label}' <<<"$out")"
  [ ! -e "$FAKE_GH/issue-edit.calls" ] || eq "issue edit calls" "" "$(cat "$FAKE_GH/issue-edit.calls")"
}

t_al_answer_labels() {
  # Given: no conventions saved, no repo label names a size
  al_repo '[{"name":"bug"},{"name":"p1"}]'
  local a got="" sep=""
  for a in triage grill task "ship --size M" close; do
    # When
    # shellcheck disable=SC2086 # the answer and its flags, as words
    al_go '[]' $a
    got="$got$sep$(jq -r '.label // "none"' <<<"$out")"; sep=,
  done
  # Then
  eq labels "bug,seed,manual,size/M,none" "$got"
}

t_al_broken_store() {
  # Given: the saved map cut off mid-file, the repo has a Size: Small label
  al_repo '[{"name":"bug"},{"name":"Size: Small"}]'
  al_save
  printf '{"acme/app": ' > "$T/conv.json"
  # When
  al_go '[]' ship --size S
  # Then
  eq label "Size: Small" "$(jq -r .label <<<"$out")"
}

t_al_repo_size_label() {
  # Given: no conventions saved, the repo has a Size: Small label
  al_repo '[{"name":"bug"},{"name":"Size: Small"}]'
  # When
  al_go '[]' ship --size S
  # Then
  eq "label and edit" 'Size: Small|issue edit 16 --repo acme/app --add-label "Size: Small"' \
    "$(jq -r .label <<<"$out")|$(cat "$FAKE_GH/issue-edit.args")"
}

t_al_first_size_label() {
  # Given: no conventions saved, two repo labels name S
  al_repo '[{"name":"Size: Small"},{"name":"size/S"}]'
  # When
  al_go '[]' ship --size S
  # Then
  eq label "Size: Small" "$(jq -r .label <<<"$out")"
}

t_al_label_list_fails() {
  # Given: no conventions saved, the repo's label list cannot be read
  al_repo '[{"name":"bug"},{"name":"Size: Small"}]'
  echo 'HTTP 404: Not Found' > "$FAKE_GH/label-list.fail"
  # When
  al_go '[]' ship --size S
  # Then
  eq "answer and edit" '{"wrote":false,"label":null,"line":"not labeled #16: could not read the labels of acme/app: HTTP 404: Not Found"}|noedit' \
    "$out|$([ -e "$FAKE_GH/issue-edit.calls" ] && echo edit || echo noedit)"
}

t_al_saved_map_no_gh() {
  # Given: the size map saved, and a label list that would fail if read
  al_repo '[]'
  echo 'HTTP 404: Not Found' > "$FAKE_GH/label-list.fail"
  al_save
  # When
  al_go '[]' ship --size S
  # Then
  eq "label and label list read" "Size: Small|no" \
    "$(jq -r .label <<<"$out")|$([ -e "$FAKE_GH/label-list.calls" ] && echo yes || echo no)"
}

t_al_remove_old() {
  # Given: #16 holds seed, the label of an earlier answer
  al_repo '[]'
  # When
  al_go '["seed"]' triage --remove seed
  # Then
  eq "line and edit" 'labeled #16 bug, took off seed|issue edit 16 --repo acme/app --add-label "bug" --remove-label "seed"' \
    "$(jq -r .line <<<"$out")|$(cat "$FAKE_GH/issue-edit.args")"
}

cases=(
  "a yes written twice edits the issue once|t_al_yes_twice_writes_once"
  "a yes on an issue its labels route writes nothing|t_al_routed_not_labeled"
  "each answer gets its label|t_al_answer_labels"
  "a broken store reads as none saved|t_al_broken_store"
  "a ship answer writes the repo's size label|t_al_repo_size_label"
  "a ship answer takes the first label of its size|t_al_first_size_label"
  "a label list that fails writes nothing|t_al_label_list_fails"
  "a saved size map makes no label-list call|t_al_saved_map_no_gh"
  "an answer takes the old label off|t_al_remove_old"
)
