# ci-times.sh: the cases for audit-ci's ci_times.py, how long a PR waits for
# its CI, seen through the JSON it prints and the fake gh. tests/run.sh
# sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

CT="$here/../../../skills/audit-ci/scripts/ci_times.py"

# ct_run <workflow> <run> <sha> <conclusion> <attempt> <end> <job>: one PR run
# of workflow 1 (CI) or 2 (Preview), made at 10:00:00 on 1 December, with one
# job that ends at <end>, a day and a time as 01T10:02:00.
ct_run() {
  local f="$FAKE_GH/workflow-runs.$1.json"
  [ -f "$f" ] || echo '{"workflow_runs":[]}' > "$f"
  jq --argjson w "$1" --argjson id "$2" --arg sha "$3" --arg c "$4" --argjson a "$5" --arg end "2026-12-${6}Z" \
    '.workflow_runs += [{id: $id, workflow_id: $w, name: "W\($w)", head_sha: $sha, event: "pull_request",
      conclusion: $c, run_attempt: $a, created_at: "2026-12-01T10:00:00Z", updated_at: $end}]' "$f" > "$f.new"
  mv "$f.new" "$f"
  jq -n --arg n "$7" --arg c "$4" --arg end "2026-12-${6}Z" \
    '{jobs: [{name: $n, conclusion: $c, created_at: "2026-12-01T10:00:00Z", started_at: "2026-12-01T10:00:00Z", completed_at: $end, steps: []}]}' \
    > "$FAKE_GH/run-jobs.run-$2.json"
}

# ct_repo: acme/app with a CI and a Preview workflow, and one PR commit whose
# job `Check` ends after 2 minutes and whose job `preview` ends after 7.
ct_repo() {
  T="$(cd "$(mktemp -d)" && pwd -P)"; fake_gh
  echo '[{"path":".github/workflows/ci.yml"},{"path":".github/workflows/preview.yml"}]' > "$FAKE_GH/repo.json"
  echo '{"workflows":[{"id":1,"path":".github/workflows/ci.yml"},{"id":2,"path":".github/workflows/preview.yml"}]}' > "$FAKE_GH/workflows.json"
  ct_run 1 11 aaa success 1 01T10:02:00 Check
  ct_run 2 12 aaa success 1 01T10:07:00 preview
}

# ct_pr: the PR result as `<results> <p50>`.
ct_pr() { jq -r '.pr_result | "\(.results) \(.p50)"' <<<"$out"; }

t_ct_required_check_stops_clock() {
  # Given: a ruleset requires Check, and classic protection requires Vercel, which no run reports
  ct_repo
  echo '{"type":"required_status_checks","parameters":{"required_status_checks":[{"context":"Check"}]}}' > "$T/rules.jsonl"
  echo '{"required_status_checks":{"contexts":["Vercel"]}}' > "$T/protection.json"
  # When
  run python3 "$CT" acme/app --rules "$T/rules.jsonl" --protection "$T/protection.json"
  # Then
  eq "result and untimed" '1 120 ["Vercel"]' "$(ct_pr) $(jq -c .pr_result.untimed <<<"$out")"
}

t_ct_no_required_check() {
  # Given: a label, added an hour after CI ended, runs the preview again for 10 seconds
  ct_repo
  ct_run 2 13 aaa success 1 01T11:00:10 preview
  jq '(.workflow_runs[] | select(.id == 13)).created_at = "2026-12-01T11:00:00Z"' "$FAKE_GH/workflow-runs.2.json" > "$T/preview.json"
  mv "$T/preview.json" "$FAKE_GH/workflow-runs.2.json"
  # When
  run python3 "$CT" acme/app
  # Then
  eq "result" "1 420" "$(ct_pr)"
}

t_ct_cancelled_run_gives_no_result() {
  # Given: a second commit whose CI was cancelled after its preview passed
  ct_repo
  ct_run 1 21 bbb cancelled 1 01T10:01:00 Check
  ct_run 2 22 bbb success 1 01T10:00:10 preview
  # When
  run python3 "$CT" acme/app
  # Then
  eq "result" "1 420" "$(ct_pr)"
}

t_ct_rerun_gives_no_result() {
  # Given: a second commit whose CI passed on a re-run a day later
  ct_repo
  ct_run 1 21 bbb success 2 02T10:00:00 Check
  ct_run 2 22 bbb success 1 01T10:00:10 preview
  echo '{"jobs":[{"name":"Check","conclusion":"failure"}]}' > "$FAKE_GH/attempt-jobs.json"
  # When
  run python3 "$CT" acme/app
  # Then
  eq "result and re-runs" '1 420 [[21,["Check"]]]' "$(ct_pr) $(jq -c '[.reruns[] | [.run, .failed_first]]' <<<"$out")"
}

t_ct_unfinished_or_unread_ci_gives_no_result() {
  # Given: commit bbb's CI still runs, and commit ccc is older than the CI runs read, so only its preview is
  ct_repo
  ct_run 1 21 bbb success 1 01T10:01:00 Check
  ct_run 2 22 bbb success 1 01T10:00:10 preview
  ct_run 2 32 ccc success 1 01T10:00:10 preview
  jq '(.workflow_runs[] | select(.id == 21)) |= (.status = "in_progress" | .conclusion = null)
    | .workflow_runs += [range(100; 300) as $id | .workflow_runs[0] | .id = $id | .event = "push" | .head_sha = "main"]' \
    "$FAKE_GH/workflow-runs.1.json" > "$T/ci.json"
  mv "$T/ci.json" "$FAKE_GH/workflow-runs.1.json"
  jq '(.workflow_runs[] | select(.id == 32)).created_at = "2026-12-01T09:00:00Z"' "$FAKE_GH/workflow-runs.2.json" > "$T/preview.json"
  mv "$T/preview.json" "$FAKE_GH/workflow-runs.2.json"
  for id in $(seq 100 299); do echo '{"jobs":[]}' > "$FAKE_GH/run-jobs.run-$id.json"; done
  # When
  run python3 "$CT" acme/app
  # Then: two workflows hold fewer than 150 runs at 50 each, so more of CI's are read
  eq "result and runs" "1 420 150" "$(ct_pr) $(jq .runs <<<"$out")"
}

cases=(
  "PR clock stops at the last required check|t_ct_required_check_stops_clock"
  "PR clock with no required check|t_ct_no_required_check"
  "cancelled run gives no PR time|t_ct_cancelled_run_gives_no_result"
  "re-run gives no PR time|t_ct_rerun_gives_no_result"
  "unfinished or unread CI gives no PR time|t_ct_unfinished_or_unread_ci_gives_no_result"
)
