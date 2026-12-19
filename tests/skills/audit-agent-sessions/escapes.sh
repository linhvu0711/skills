# escapes.sh: the cases for audit-agent-sessions' escapes.py, run in a temp
# repo with a bare origin and the fake gh. tests/run.sh sources this file
# after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

# escapes_repo [<c3 file> [<c3 subject>]] [<PR 7 mergedAt>]: a repo whose main
# on a bare origin holds c1 "feat: add a" (a.txt), c2 "feat: add b" (b.txt),
# and c3, which writes <c3 file> (a.txt) with <c3 subject> ("fix: correct a"),
# committed 2026-12-10; PRs 7, 8, and 9 merged them, and a transcript in tr/
# holds ship's MERGED line for PR 7. C1_TEXT, C2_FILE, C2_TEXT, and C3_TEXT,
# when set, give c1's a.txt, c2's file (b.txt) and its text, and c3's text, as
# printf %b reads them. Sets C1, C2, C3.
escapes_repo() {
  local c3_file="${1:-a.txt}" c3_subject="${2:-fix: correct a}" merged7="${3:-2026-12-01T00:00:00Z}"
  repo; fake_gh
  git init -q --bare "$T/remote.git"; git remote add origin "$T/remote.git"
  export GIT_COMMITTER_DATE=2026-12-01T00:00:00Z
  printf '%b' "${C1_TEXT:-one\n}" > a.txt; git add a.txt; git commit -qm "feat: add a"; C1="$(git rev-parse HEAD)"
  printf '%b' "${C2_TEXT:-two\n}" > "${C2_FILE:-b.txt}"; git add -A; git commit -qm "feat: add b"; C2="$(git rev-parse HEAD)"
  export GIT_COMMITTER_DATE=2026-12-10T00:00:00Z
  printf '%b' "${C3_TEXT:-uno\n}" > "$c3_file"; git add "$c3_file"; git commit -qm "$c3_subject"; C3="$(git rev-parse HEAD)"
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

t_escapes_maps_rebased_commits() {
  # Given: PR 7 was rebased onto main as c1 and c2, so its own commit oids
  # are not on main and only c2 is its merge commit.
  escapes_repo
  jq -c --arg c2 "$C2" '[.[] | select(.number != 8) | if .number == 7 then .commits = [{"oid":"1111111111111111111111111111111111111111"},{"oid":"2222222222222222222222222222222222222222"}] | .mergeCommit.oid = $c2 else . end]' \
    "$FAKE_GH/pr-list..json" > "$T/prs.json"; mv "$T/prs.json" "$FAKE_GH/pr-list..json"
  printf '[{"number":7,"merged_at":"2026-12-01T00:00:00Z"}]\n' > "$FAKE_GH/commit-pulls.$C1.json"
  # When
  escapes
  # Then
  eq exit 0 "$code"
  eq rows '[7]' "$(jq -c '[.rows[].pr]' <<<"$out")"
}

t_escapes_counts_fix_made_before_the_merge() {
  # Given: c3 was written on a branch on Dec 10, a day before PR 7 merged,
  # and reached main with PR 9 on Dec 12.
  escapes_repo a.txt "fix: correct a" 2026-12-11T00:00:00Z
  jq -c '[.[] | if .number == 9 then .mergedAt = "2026-12-12T00:00:00Z" else . end]' \
    "$FAKE_GH/pr-list..json" > "$T/prs.json"; mv "$T/prs.json" "$FAKE_GH/pr-list..json"
  # When
  escapes
  # Then
  eq exit 0 "$code"
  eq rows '[{"pr":7,"days":1}]' "$(jq -c '[.rows[] | {pr, days}]' <<<"$out")"
}

t_escapes_reads_hunks_after_a_removed_dash_line() {
  # Given: a.txt's first line, "-- note", is c1's and its last is c2's; c3
  # removes the first and changes the last, two hunks of one file.
  C1_TEXT='-- note\nkeep\nkeep2\none\n' C2_FILE=a.txt C2_TEXT='-- note\nkeep\nkeep2\ntwo\n' \
    C3_TEXT='keep\nkeep2\ndos\n' escapes_repo
  # When
  escapes
  # Then
  eq exit 0 "$code"
  eq rows '[7,8]' "$(jq -c '[.rows[].pr]' <<<"$out")"
}

t_escapes_counts_fix_merged_in_the_window() {
  # Given: c4 "fix: correct a" was written on Nov 20, before the window, and
  # reached main with a merge on Dec 10, inside it, as PR 10.
  escapes_repo c.txt "tidy: add c"
  git checkout -q -b late-fix "$C2"
  echo uno > a.txt; git add a.txt
  GIT_COMMITTER_DATE=2026-11-20T00:00:00Z git commit -qm "fix: correct a"; c4="$(git rev-parse HEAD)"
  git checkout -q -
  GIT_COMMITTER_DATE=2026-12-10T00:00:00Z git merge -q --no-ff late-fix -m "Merge late-fix"
  git push -q origin HEAD:main
  jq -c --arg c4 "$c4" --arg m "$(git rev-parse HEAD)" '. + [{"number":10,"url":"https://github.com/acme/app/pull/10","title":"late fix","mergedAt":"2026-12-10T00:00:00Z","mergeCommit":{"oid":$m},"commits":[{"oid":$c4}]}]' \
    "$FAKE_GH/pr-list..json" > "$T/prs.json"; mv "$T/prs.json" "$FAKE_GH/pr-list..json"
  # When
  escapes
  # Then
  eq exit 0 "$code"
  eq rows '[7]' "$(jq -c '[.rows[].pr]' <<<"$out")"
}

t_escapes_leaves_out_recent_merges() {
  # Given
  escapes_repo a.txt "fix: correct a" 2026-12-15T00:00:00Z
  # When
  escapes
  # Then
  eq exit 0 "$code"
  eq counts '{"left_out":1,"ship":{"escapes":0,"merged":0},"other_merged":2}' \
    "$(jq -c '{left_out, ship, other_merged: .other.merged}' <<<"$out")"
}

t_escapes_none_when_no_pr_escaped() {
  # Given
  escapes_repo c.txt
  # When
  escapes
  # Then
  eq exit 0 "$code"
  eq result '{"state":"counted","rows":[],"merged":3}' \
    "$(jq -c '{state, rows, merged: (.ship.merged + .other.merged)}' <<<"$out")"
}

t_escapes_not_counted_with_no_fix_commits() {
  # Given
  escapes_repo a.txt "tidy: correct a"
  # When
  escapes
  # Then
  eq exit 0 "$code"
  eq state no_fixes "$(jq -r .state <<<"$out")"
}

t_escapes_not_counted_when_gh_fails() {
  # Given
  escapes_repo
  printf 'gh: HTTP 502\n' > "$FAKE_GH/pr-list.fail"
  # When
  escapes
  # Then
  eq exit 0 "$code"
  eq result '{"state":"gh_failed","error":"gh: HTTP 502"}' "$(jq -c '{state, error}' <<<"$out")"
}

cases=(
  "counts a ship PR a later fix PR changed|t_escapes_counts_ship_pr_a_later_fix_changed"
  "counts a rebased PR's earlier commit|t_escapes_maps_rebased_commits"
  "counts a fix made before the PR merged|t_escapes_counts_fix_made_before_the_merge"
  "reads every hunk after a removed line that starts with dashes|t_escapes_reads_hunks_after_a_removed_dash_line"
  "counts a fix merged in the window but written before it|t_escapes_counts_fix_merged_in_the_window"
  "leaves out a PR merged in the last 7 days|t_escapes_leaves_out_recent_merges"
  "says none when no PR escaped|t_escapes_none_when_no_pr_escaped"
  "says not counted with no fix commits|t_escapes_not_counted_with_no_fix_commits"
  "says not counted when gh fails|t_escapes_not_counted_when_gh_fails"
)
