# escapes.sh: the cases for audit-agent-sessions' escapes.py, run in a temp
# repo with a bare origin and the fake gh. tests/run.sh sources this file
# after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

# escapes_repo [<c3 file> [<c3 subject>]] [<PR 7 mergedAt>]: a repo whose main
# on a bare origin holds c1 "feat: add a" (a.txt), c2 "feat: add b" (b.txt),
# and c3, which writes <c3 file> (a.txt) with <c3 subject> ("fix: correct a"),
# committed 2026-12-10; PRs 7, 8, and 9 merged them, and a transcript in tr/
# holds ship's MERGED line for PR 7. Sets C1, C2, C3.
escapes_repo() {
  local c3_file="${1:-a.txt}" c3_subject="${2:-fix: correct a}" merged7="${3:-2026-12-01T00:00:00Z}"
  repo; fake_gh
  git init -q --bare "$T/remote.git"; git remote add origin "$T/remote.git"
  export GIT_COMMITTER_DATE=2026-12-01T00:00:00Z
  echo one > a.txt; git add a.txt; git commit -qm "feat: add a"; C1="$(git rev-parse HEAD)"
  echo two > b.txt; git add b.txt; git commit -qm "feat: add b"; C2="$(git rev-parse HEAD)"
  export GIT_COMMITTER_DATE=2026-12-10T00:00:00Z
  echo uno > "$c3_file"; git add "$c3_file"; git commit -qm "$c3_subject"; C3="$(git rev-parse HEAD)"
  unset GIT_COMMITTER_DATE
  git push -q origin HEAD:main
  printf '{"defaultBranchRef":{"name":"main"}}\n' > "$FAKE_GH/repo-view.json"
  cat > "$FAKE_GH/pr-list..json" <<EOF
[{"number":7,"url":"https://github.com/acme/app/pull/7","title":"add a","mergedAt":"$merged7","mergeCommit":{"oid":"$C1"},"commits":[{"oid":"$C1"}]},
 {"number":8,"url":"https://github.com/acme/app/pull/8","title":"add b","mergedAt":"2026-12-01T00:00:00Z","mergeCommit":{"oid":"$C2"},"commits":[{"oid":"$C2"}]},
 {"number":9,"url":"https://github.com/acme/app/pull/9","title":"correct a","mergedAt":"2026-12-10T00:00:00Z","mergeCommit":{"oid":"$C3"},"commits":[{"oid":"$C3"}]}]
EOF
  mkdir -p "$T/tr"; printf 'MERGED https://github.com/acme/app/pull/7 merge abc1234\n' > "$T/tr/1-main.md"
}

escapes() { run python3 "$here/../../../skills/audit-agent-sessions/scripts/escapes.py" acme/app --transcripts "$T/tr" --since 2026-11-25 --until 2026-12-19; }

t_escapes_counts_ship_pr_a_later_fix_changed() {
  # Given
  escapes_repo
  # When
  escapes
  # Then
  eq exit 0 "$code"
  eq state counted "$(jq -r .state <<<"$out")"
  eq ship '{"escapes":1,"merged":1}' "$(jq -c .ship <<<"$out")"
  eq other '{"escapes":0,"merged":2}' "$(jq -c .other <<<"$out")"
  eq rows '[{"pr":7,"by":"ship","subject":"fix: correct a","days":9,"test":false}]' \
    "$(jq -c '[.rows[] | {pr, by, subject: .fixes[0].subject, days, test}]' <<<"$out")"
}

cases=(
  "counts a ship PR a later fix PR changed|t_escapes_counts_ship_pr_a_later_fix_changed"
)
