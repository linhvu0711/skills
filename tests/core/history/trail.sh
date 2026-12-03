# trail.sh: the cases for the core's history/trail.py, which prints the
# commits, PRs, and issues behind some lines of code, seen through the fake
# gh. tests/run.sh sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

TR="$here/../../../core/history/trail.py"

t_tr_reads_every_page() {
  # Given: a repo whose one commit adds a.txt; GitHub ties it to PR 7, whose comments come in two pages
  repo; printf 'a\n' > a.txt; git add a.txt; git commit -qm 'add a'
  fake_gh
  echo '{"nameWithOwner":"acme/app"}' > "$FAKE_GH/repo-view.json"
  cat > "$FAKE_GH/graphql.1.json" <<'JSON'
{"data":{"repository":{"object":{"associatedPullRequests":{"nodes":[{"id":"PR_7","number":7,"title":"Add a","url":"https://github.com/acme/app/pull/7","body":"","closingIssuesReferences":{"nodes":[],"pageInfo":{"hasNextPage":false,"endCursor":null}},"reviews":{"nodes":[],"pageInfo":{"hasNextPage":false,"endCursor":null}},"comments":{"nodes":[{"author":{"login":"ann"},"body":"first page"}],"pageInfo":{"hasNextPage":true,"endCursor":"c1"}}}]}}}}}
JSON
  cat > "$FAKE_GH/graphql.2.json" <<'JSON'
{"data":{"node":{"comments":{"nodes":[{"author":{"login":"bo"},"body":"second page"}],"pageInfo":{"hasNextPage":false,"endCursor":"c2"}}}}}
JSON
  # When
  run python3 "$TR" a.txt
  # Then
  eq comments "$(printf '    comment @ann: first page\n    comment @bo: second page')" "$(grep '^    comment @' <<<"$out")"
}

cases=(
  "a PR's list longer than one page is read to its end|t_tr_reads_every_page"
)
