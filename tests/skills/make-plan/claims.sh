# claims.sh: the cases for make-plan's claims.py. tests/run.sh sources this
# file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

claims() { run python3 "$here/../../../skills/make-plan/scripts/claims.py" "$@"; }

t_claims_reads_pages_claims_open_pr_once() {
  # Given: page 1 links a closed PR and has more events; page 2 links one open PR twice, as closing and as mentioned
  fake_gh
  cat > "$FAKE_GH/graphql.1.json" <<'JSON'
{"data": {"viewer": {"login": "me"}, "repository": {"issue": {
  "assignees": {"nodes": []},
  "closedByPullRequestsReferences": {"nodes": [], "pageInfo": {"hasNextPage": false, "endCursor": null}},
  "timelineItems": {"nodes": [{"source": {"number": 7, "title": "Old try", "url": "https://github.com/acme/shop/pull/7", "state": "CLOSED", "author": {"login": "ann"}}}],
    "pageInfo": {"hasNextPage": true, "endCursor": "e1"}}}}}}
JSON
  cat > "$FAKE_GH/graphql.2.json" <<'JSON'
{"data": {"viewer": {"login": "me"}, "repository": {"issue": {
  "assignees": {"nodes": []},
  "closedByPullRequestsReferences": {"nodes": [{"number": 9, "title": "Add notes", "url": "https://github.com/acme/shop/pull/9", "state": "OPEN", "author": {"login": "bob"}}],
    "pageInfo": {"hasNextPage": false, "endCursor": "c1"}},
  "timelineItems": {"nodes": [{"source": {"number": 9, "title": "Add notes", "url": "https://github.com/acme/shop/pull/9", "state": "OPEN", "author": {"login": "bob"}}}],
    "pageInfo": {"hasNextPage": false, "endCursor": "e2"}}}}}}
JSON
  # When
  claims acme/shop 42
  # Then
  eq exit 0 "$code"
  eq stdout '#42 pr #9 "Add notes" @bob https://github.com/acme/shop/pull/9' "$out"
  eq calls 2 "$(cat "$FAKE_GH/graphql.calls")"
}

cases=(
  "claims reads two pages and claims the open PR once|t_claims_reads_pages_claims_open_pr_once"
)
