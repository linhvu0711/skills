# rate.sh: the cases for the core's route/rate.sh, the rating writer that
# puts a ticket's difficulty label in the Label store and its Difficulty
# lines on the issue, seen through the store and the fake gh. tests/run.sh sources this file after lib.sh and
# runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

RW="$here/../../../core/route/rate.sh"

# rw_go <labels-json> [flags...]: the writer on issue #16 of acme/app, open,
# with these labels, no sub-issues, and no PRs.
rw_go() {
  local labels="$1" json; shift
  json="$(jq -cn --argjson l "$labels" \
    '{number: 16, state: "OPEN", labels: $l, subIssues: {nodes: []},
      closedByPullRequestsReferences: {nodes: []}}')"
  run bash "$RW" acme/app "$@" <<<"$json"
}

# rw_store: #16's labels in the store, as show prints them.
rw_store() { python3 "$here/../../../core/github/label_store.py" show acme/app 16; }

t_rw_writes_both() {
  # Given: #16 of acme/app, open, size/M in the store; the comment succeeds
  T="$(cd "$(mktemp -d)" && pwd -P)"; fake_gh; fake_labels acme/app 16 size/M; : > "$FAKE_GH/issue-comment.json"
  # When
  rw_go '["size/M"]' --unknowns low "one file" --stakes high "a saved file format"
  # Then
  eq "store and comment" '{"16":["difficulty/medium","size/M"]}|issue comment 16 --repo acme/app --body - Difficulty: medium   - Unknowns: low. one file   - Stakes: high. a saved file format' \
    "$(rw_store)|$(cat "$FAKE_GH/issue-comment.args")"
}

t_rw_twice_writes_once() {
  # Given: #16 with size/M; after run 1 the store holds difficulty/medium too
  T="$(cd "$(mktemp -d)" && pwd -P)"; fake_gh; fake_labels acme/app 16 size/M; : > "$FAKE_GH/issue-comment.json"
  # When: the same answers, twice
  rw_go '["size/M"]' --unknowns low "one file" --stakes high "a saved file format"
  rw_go '["size/M","difficulty/medium"]' --unknowns low "one file" --stakes high "a saved file format"
  # Then
  eq "store and comments" '{"16":["difficulty/medium","size/M"]}|1' "$(rw_store)|$(cat "$FAKE_GH/issue-comment.calls")"
}

t_rw_store_unwritable() {
  # Given: #16 with size/M, then the store cut off mid-file
  T="$(cd "$(mktemp -d)" && pwd -P)"; fake_gh; fake_labels acme/app 16 size/M; : > "$FAKE_GH/issue-comment.json"
  printf '{"acme/app": ' > "$T/labels.json"
  # When
  rw_go '["size/M"]' --unknowns high "x" --stakes high "y"
  # Then
  line="$(jq -r '.lines[0]' <<<"$out")"
  eq "line start and comments" 'not labeled #16:|1' "${line:0:16}|$(cat "$FAKE_GH/issue-comment.calls")"
  has line "$T/labels.json" "$line"
}

cases=(
  "writes the rating to the store and the comment|t_rw_writes_both"
  "a rating written twice writes once|t_rw_twice_writes_once"
  "a store that cannot be written still comments|t_rw_store_unwritable"
)
