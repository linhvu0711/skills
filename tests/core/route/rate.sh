# rate.sh: the cases for the core's route/rate.sh, the rating writer that
# puts a ticket's difficulty label and its Difficulty lines on the issue,
# seen through the fake gh. tests/run.sh sources this file after lib.sh and
# runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

RW="$here/../../../core/route/rate.sh"

# rw_go <labels-json> [flags...]: the writer on issue #16 of acme/app, open,
# with these labels, no sub-issues, and no PRs.
rw_go() {
  local labels="$1" json; shift
  json="$(jq -cn --argjson l "$labels" \
    '{number: 16, state: "OPEN", labels: {nodes: [$l[] | {name: .}]}, subIssues: {nodes: []},
      closedByPullRequestsReferences: {nodes: []}}')"
  run bash "$RW" acme/app "$@" <<<"$json"
}

t_rw_writes_both() {
  # Given: #16 of acme/app, open, label size/M; the edit and the comment succeed
  T="$(cd "$(mktemp -d)" && pwd -P)"; fake_gh; : > "$FAKE_GH/issue-edit.json"; : > "$FAKE_GH/issue-comment.json"
  # When
  rw_go '["size/M"]' --unknowns low "one file" --stakes high "a saved file format"
  # Then
  eq writes 'issue edit 16 --repo acme/app --add-label "difficulty/medium"|issue comment 16 --repo acme/app --body - Difficulty: medium   - Unknowns: low. one file   - Stakes: high. a saved file format|medium' \
    "$(cat "$FAKE_GH/issue-edit.args")|$(cat "$FAKE_GH/issue-comment.args")|$(jq -r .level <<<"$out")"
}

t_rw_twice_writes_once() {
  # Given: #16 with size/M; after run 1 GitHub shows it with difficulty/medium too
  T="$(cd "$(mktemp -d)" && pwd -P)"; fake_gh; : > "$FAKE_GH/issue-edit.json"; : > "$FAKE_GH/issue-comment.json"
  # When: the same answers, twice
  rw_go '["size/M"]' --unknowns low "one file" --stakes high "a saved file format"
  rw_go '["size/M","difficulty/medium"]' --unknowns low "one file" --stakes high "a saved file format"
  # Then
  eq calls "1 1" "$(cat "$FAKE_GH/issue-edit.calls") $(cat "$FAKE_GH/issue-comment.calls")"
}

t_rw_refused_label_comments() {
  # Given: #16 with size/M; GitHub refuses the edit, and the lookup finds the label
  T="$(cd "$(mktemp -d)" && pwd -P)"; fake_gh; : > "$FAKE_GH/issue-comment.json"
  echo "HTTP 403: no access" > "$FAKE_GH/issue-edit.fail"; echo '{}' > "$FAKE_GH/label.json"
  # When
  rw_go '["size/M"]' --unknowns high "x" --stakes high "y"
  # Then
  eq result '{"level":"hard","lines":["not labeled #16: HTTP 403: no access"]} 1' "$out $(cat "$FAKE_GH/issue-comment.calls")"
}

cases=(
  "writes the label and the comment|t_rw_writes_both"
  "a rating written twice writes once|t_rw_twice_writes_once"
  "a refused label still comments|t_rw_refused_label_comments"
)
