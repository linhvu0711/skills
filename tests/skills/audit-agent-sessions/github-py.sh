# github-py.sh: the cases for audit-agent-sessions' github.py, run against the
# fake gh. tests/run.sh sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

# walks_history: walks.md's four commits on GitHub, newest first, c4 to c1;
# c4, c3, and c1 hold the line "pin the walk clock", c2 does not.
walks_history() {
  fake_gh
  cat > "$FAKE_GH/commits.json" <<'JSON'
[{"sha":"c4c4c4c","commit":{"committer":{"date":"2026-12-16T02:00:00Z"}}},
 {"sha":"c3c3c3c","commit":{"committer":{"date":"2026-12-10T02:00:00Z"}}},
 {"sha":"c2c2c2c","commit":{"committer":{"date":"2026-12-05T02:00:00Z"}}},
 {"sha":"c1c1c1c","commit":{"committer":{"date":"2026-12-01T02:00:00Z"}}}]
JSON
  printf '# Walks\npin the walk clock\nfilm each walk\n' > "$FAKE_GH/contents.c4c4c4c.json"
  printf '# Walks\npin the walk clock\n' > "$FAKE_GH/contents.c3c3c3c.json"
  printf '# Walks\n' > "$FAKE_GH/contents.c2c2c2c.json"
  printf '# Walks\npin the walk clock\n' > "$FAKE_GH/contents.c1c1c1c.json"
}

landed() { run python3 "$here/../../../skills/audit-agent-sessions/scripts/github.py" landed acme/app walks.md --text "pin the walk clock"; }

t_landed_first_day_of_last_run() {
  # Given
  walks_history
  # When
  landed
  # Then
  eq exit 0 "$code"
  eq out '{"file": "walks.md", "date": "2026-12-10", "sha": "c3c3c3c"}' "$out"
}

t_landed_day_its_pr_merged() {
  # Given: c3 sat on a branch until its PR merged two days later.
  walks_history
  printf '[{"number":5,"merged_at":"2026-12-12T09:00:00Z"}]\n' > "$FAKE_GH/commit-pulls.c3c3c3c.json"
  # When
  landed
  # Then
  eq exit 0 "$code"
  eq date 2026-12-12 "$(jq -r .date <<<"$out")"
}

t_landed_unknown_when_not_on_main() {
  # Given
  walks_history
  printf '# Walks\nfilm each walk\n' > "$FAKE_GH/contents.c4c4c4c.json"
  # When
  landed
  # Then
  eq exit 0 "$code"
  eq unknown "text not in the file on the default branch" "$(jq -r .unknown <<<"$out")"
}

t_list_issues_no_readable_pr() {
  # Given: issue 1 has no PR, PR 9 closes 2 and 3, PR 10 closes 4 and cannot
  # be read, and a PR of another repo closes 5.
  fake_gh
  local n=0 ref
  for ref in "" acme/app/pull/9 acme/app/pull/9 acme/app/pull/10 acme/lib/pull/3; do
    n=$((n + 1))
    jq -n --argjson n "$n" --arg ref "$ref" '{number: $n, url: "https://github.com/acme/app/issues/\($n)", title: "t",
      closedByPullRequestsReferences: (if $ref == "" then [] else [{url: "https://github.com/\($ref)"}] end)}' > "$FAKE_GH/issue-view.$n.json"
  done
  printf '{"number":9,"url":"https://github.com/acme/app/pull/9","title":"t","headRefName":"fix/two-three","createdAt":"2026-12-10T02:00:00Z"}\n' > "$FAKE_GH/pr-view.1.json"
  printf 'gh: no access\n' > "$FAKE_GH/pr-view.2.fail"
  mkdir "$T/transcripts"
  # When
  run python3 "$here/../../../skills/audit-agent-sessions/scripts/github.py" list acme/app --transcripts "$T/transcripts" --issues 1 2 3 4 5
  # Then
  eq exit 0 "$code"
  eq read_issues "1 4 5" "$(jq -r '[.read_issues[].number] | join(" ")' <<<"$out")"
}

cases=(
  "landed gives the first day of the line's last unbroken run|t_landed_first_day_of_last_run"
  "landed gives the day the line's PR merged|t_landed_day_its_pr_merged"
  "landed says unknown when the line is not on main|t_landed_unknown_when_not_on_main"
  "github.py list --issues reads each issue no readable PR closes|t_list_issues_no_readable_pr"
)
