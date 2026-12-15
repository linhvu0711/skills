# ready.sh: the cases for ready-pr's ready.sh. tests/run.sh sources this file
# after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

# Items of a status check rollup, as `gh pr view` gives them.
ci_green='{"__typename":"CheckRun","name":"check","status":"COMPLETED","conclusion":"SUCCESS"}'
ci_red='{"__typename":"CheckRun","name":"check","status":"COMPLETED","conclusion":"FAILURE"}'
ci_pending='{"__typename":"CheckRun","name":"check","status":"IN_PROGRESS","conclusion":null}'
# Review bots post into the rollup like CI: Devin Review as a commit status,
# Cursor Bugbot as a check run.
devin_green='{"__typename":"StatusContext","context":"Devin Review","state":"SUCCESS"}'
devin_pending='{"__typename":"StatusContext","context":"Devin Review","state":"PENDING"}'
bugbot_running='{"__typename":"CheckRun","name":"Cursor Bugbot","status":"IN_PROGRESS","conclusion":null}'
bugbot_neutral='{"__typename":"CheckRun","name":"Cursor Bugbot","status":"COMPLETED","conclusion":"NEUTRAL"}'
bugbot_red='{"__typename":"CheckRun","name":"Cursor Bugbot","status":"COMPLETED","conclusion":"FAILURE"}'

# pr_json <file> <mergeStateStatus> <mergeable> <reviewDecision> <isDraft> <rollup>:
# a `gh pr view` answer for PR 7 of acme/app, head abc1234def5678, in $FAKE_GH.
pr_json() {
  jq -n --arg ms "$2" --arg m "$3" --arg rd "$4" --argjson d "$5" --argjson r "$6" '{
    number: 7, url: "https://github.com/acme/app/pull/7", title: "fix: demo", state: "OPEN",
    isCrossRepository: false, baseRefName: "main", headRefName: "fix/7-demo",
    headRefOid: "abc1234def5678", author: {login: "author"}, mergeable: $m,
    mergeStateStatus: $ms, reviewDecision: $rd, isDraft: $d, statusCheckRollup: $r }' > "$FAKE_GH/$1"
}

# threads_json <nodes>: a review threads answer with these nodes, one page.
threads_json() {
  jq -n --argjson n "$1" '{data: {repository: {pullRequest: {reviewThreads:
    {pageInfo: {hasNextPage: false, endCursor: null}, nodes: $n}}}}}' > "$FAKE_GH/graphql.json"
}

# required_json <protection contexts> <ruleset contexts>: the required checks of
# the base branch, from branch protection and from a ruleset.
required_json() {
  jq -n --argjson c "$1" '{protection: {enabled: true, required_status_checks: {contexts: $c}}}' > "$FAKE_GH/branch.json"
  jq -n --argjson c "$2" '[{type: "required_status_checks",
    parameters: {required_status_checks: [$c[] | {context: .}]}}]' > "$FAKE_GH/rules.json"
}

# ready [<flag>...]: ready.sh on PR 7 as `author`, with no threads, no
# required checks, and no comments, reviews, or reactions unless written.
ready() {
  [ -f "$FAKE_GH/graphql.json" ] || threads_json '[]'
  [ -f "$FAKE_GH/branch.json" ] || required_json '[]' '[]'
  local k
  for k in issue-comments reviews reactions; do
    [ -f "$FAKE_GH/$k.json" ] || echo '[]' > "$FAKE_GH/$k.json"
  done
  run bash "$here/../../../skills/ready-pr/scripts/ready.sh" acme/app 7 --me author "$@"
}

# line <n>: line n of the last run's stdout.
line() { printf '%s\n' "$out" | sed -n "$1p"; }

url="https://github.com/acme/app/pull/7"

t_ready_clean() {
  fake_gh; pr_json pr-view.json CLEAN MERGEABLE "" false "[$ci_green]"
  ready
  eq exit 0 "$code"
  eq "line 1" "READY $url" "$(line 1)"
  eq "line 2" "checks: 1 green on abc1234def5678 · open threads: 0 · merge state: CLEAN" "$(line 2)"
}

t_ready_gh_hint() {
  # Given: a clean PR; gh prints a hint on stderr beside its answer
  fake_gh; pr_json pr-view.json CLEAN MERGEABLE "" false "[$ci_green]"
  printf '%s\n' 'hint: if you need to wait for this pull request to be reviewed, merged, or closed before continuing, use this instead of polling:' > "$FAKE_GH/pr-view.stderr"
  # When
  ready
  # Then
  eq "line 1" "READY $url" "$(line 1)"
}

t_ready_behind() {
  fake_gh; pr_json pr-view.json BEHIND MERGEABLE "" false "[$ci_green]"
  ready
  eq exit 0 "$code"
  eq "line 1" "READY $url" "$(line 1)"
  eq "line 2" "checks: 1 green on abc1234def5678 · open threads: 0 · merge state: BEHIND" "$(line 2)"
}

t_ready_dirty() {
  fake_gh; pr_json pr-view.json DIRTY CONFLICTING "" false "[$ci_green]"
  ready
  eq exit 1 "$code"
  eq "line 1" "BLOCKED $url" "$(line 1)"
  eq "line 2" "mergeable is CONFLICTING; merge state is DIRTY" "$(line 2)"
}

t_ready_bot_pending() {
  fake_gh; pr_json pr-view.json CLEAN MERGEABLE "" false "[$ci_green,$devin_pending]"
  ready
  eq exit 2 "$code"
  eq "line 1" "WAITING $url" "$(line 1)"
  eq "line 2" "1 check(s) pending: Devin Review" "$(line 2)"
}

t_ready_thread_waits() {
  fake_gh; pr_json pr-view.json CLEAN MERGEABLE "" false "[$ci_green]"
  threads_json '[{"id":"T1","isResolved":false,"path":"a.sh","line":3,"opener":{"nodes":[{"body":"fix this"}]},"latest":{"nodes":[{"author":{"login":"reviewer"},"body":"fix this"}]}}]'
  ready
  eq exit 1 "$code"
  eq "line 1" "BLOCKED $url" "$(line 1)"
  eq "line 2" "1 review thread(s) wait for the author" "$(line 2)"
  eq "line 3" "T1 a.sh:3 last=reviewer :: fix this" "$(line 3)"
}

t_ready_marker_thread_waits() {
  # Given: a thread whose last comment is a review tool's Resolved reply, still open
  fake_gh; pr_json pr-view.json CLEAN MERGEABLE "" false "[$ci_green]"
  threads_json '[{"id":"T1","isResolved":false,"path":"a.sh","line":3,"opener":{"nodes":[{"body":"fix this"}]},"latest":{"nodes":[{"author":{"login":"reviewer"},"body":"✅ **Resolved** in abc1234"}]}}]'
  # When
  ready
  # Then
  eq exit 1 "$code"
  eq "line 1" "BLOCKED $url" "$(line 1)"
}

t_ready_resolved_thread_done() {
  # Given: the same thread, resolved on GitHub
  fake_gh; pr_json pr-view.json CLEAN MERGEABLE "" false "[$ci_green]"
  threads_json '[{"id":"T1","isResolved":true,"path":"a.sh","line":3,"opener":{"nodes":[{"body":"fix this"}]},"latest":{"nodes":[{"author":{"login":"reviewer"},"body":"✅ **Resolved** in abc1234"}]}}]'
  # When
  ready
  # Then
  eq exit 0 "$code"
  eq "line 2" "checks: 1 green on abc1234def5678 · open threads: 0 · merge state: CLEAN" "$(line 2)"
}

t_ready_blocked_waiting_approval() {
  fake_gh; pr_json pr-view.json BLOCKED MERGEABLE REVIEW_REQUIRED false "[$ci_green]"
  ready
  eq exit 0 "$code"
  eq "line 1" "READY $url (waiting for approval)" "$(line 1)"
  eq "line 2" "checks: 1 green on abc1234def5678 · open threads: 0 · merge state: BLOCKED" "$(line 2)"
}

t_ready_blocked_changes_requested() {
  fake_gh; pr_json pr-view.json BLOCKED MERGEABLE CHANGES_REQUESTED false "[$ci_green]"
  ready
  eq exit 1 "$code"
  eq "line 1" "BLOCKED $url" "$(line 1)"
  eq "line 2" "changes requested" "$(line 2)"
}

t_ready_blocked_red_check() {
  fake_gh; pr_json pr-view.json BLOCKED MERGEABLE REVIEW_REQUIRED false "[$ci_red]"
  ready
  eq exit 1 "$code"
  eq "line 1" "BLOCKED $url" "$(line 1)"
  eq "line 2" "1 check(s) red: check" "$(line 2)"
}

t_ready_replaced_cancel_not_red() {
  # Given: a run cancelled by a newer run of the same check, which passed
  fake_gh; runs_json 11=5 12=5
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$(check_run check COMPLETED CANCELLED "$job22" CI 2026-12-14T10:00:00Z),$(check_run check COMPLETED SUCCESS "$job44" CI 2026-12-14T10:05:00Z)]"
  # When
  ready
  # Then
  eq "line 1" "READY $url" "$(line 1)"
}

t_ready_newer_failure_red() {
  # Given: a green run, then a newer red run of the same check
  fake_gh; runs_json 11=5 12=5
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$(check_run check COMPLETED SUCCESS "$job22" CI 2026-12-14T10:00:00Z),$(check_run check COMPLETED FAILURE "$job44" CI 2026-12-14T10:05:00Z)]"
  # When
  ready
  # Then
  eq "line 2" "1 check(s) red: check" "$(line 2)"
}

t_ready_newer_run_pending() {
  # Given: a cancelled run, then a newer run of the same check still running
  fake_gh; runs_json 11=5 12=5
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$(check_run check COMPLETED CANCELLED "$job22" CI 2026-12-14T10:00:00Z),$(check_run check IN_PROGRESS "" "$job44" CI 2026-12-14T10:05:00Z)]"
  # When
  ready
  # Then
  eq exit 2 "$code"
  eq "line 1" "WAITING $url" "$(line 1)"
  eq "line 2" "1 check(s) pending: check" "$(line 2)"
}

t_ready_same_name_two_workflows() {
  # Given: a check named check, red in workflow B, and a newer green one in workflow A
  fake_gh
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$(check_run check COMPLETED FAILURE "$job22" B 2026-12-14T10:00:00Z),$(check_run check COMPLETED SUCCESS "$job33" A 2026-12-14T10:05:00Z)]"
  # When
  ready
  # Then
  eq "line 1" "BLOCKED $url" "$(line 1)"
}

t_ready_same_name_two_apps() {
  # Given: a check named scan from two outside apps, no workflow; the red one is older
  fake_gh
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$(check_run scan COMPLETED FAILURE "$job22" "" 2026-12-14T10:00:00Z),$(check_run scan COMPLETED SUCCESS "$job33" "" 2026-12-14T10:05:00Z)]"
  # When
  ready
  # Then
  eq "line 1" "BLOCKED $url" "$(line 1)"
}

t_ready_unstarted_cancel_not_red() {
  # Given: a run cancelled before it started, then a newer run of the same check that passed
  fake_gh; runs_json 11=5 12=5
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$(check_run check COMPLETED CANCELLED "$job22" CI 0001-01-01T00:00:00Z),$(check_run check COMPLETED SUCCESS "$job44" CI 2026-12-14T10:05:00Z)]"
  # When
  ready
  # Then
  eq "line 1" "READY $url" "$(line 1)"
}

t_ready_late_start_older_run() {
  # Given: two runs of check from one workflow file; the older run started last and passed, the newer one failed
  fake_gh; runs_json 11=5 12=5
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$(check_run check COMPLETED SUCCESS "$job22" CI 2026-12-14T10:05:00Z),$(check_run check COMPLETED FAILURE "$job44" CI 2026-12-14T10:00:00Z)]"
  # When
  ready
  # Then
  eq "line 1" "BLOCKED $url" "$(line 1)"
  eq "line 2" "1 check(s) red: check" "$(line 2)"
}

t_ready_older_run_still_running() {
  # Given: two runs of check from one workflow file; the older one still runs, the newer one failed
  fake_gh; runs_json 11=5 12=5
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$(check_run check IN_PROGRESS "" "$job22" CI 2026-12-14T10:00:00Z),$(check_run check COMPLETED FAILURE "$job44" CI 2026-12-14T10:05:00Z)]"
  # When
  ready
  # Then
  eq "line 2" "1 check(s) red: check" "$(line 2)"
}

t_ready_same_name_two_files() {
  # Given: workflow files 5 and 6, both named CI with a job named check; file 5's run failed, file 6's newer run passed
  fake_gh; runs_json 11=5 12=6
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$(check_run check COMPLETED FAILURE "$job22" CI 2026-12-14T10:00:00Z),$(check_run check COMPLETED SUCCESS "$job44" CI 2026-12-14T10:05:00Z)]"
  # When
  ready
  # Then
  eq "line 1" "BLOCKED $url" "$(line 1)"
  has "runs args" "head_sha=abc1234def5678" "$(cat "$FAKE_GH/runs.args")"
}

t_ready_same_name_two_jobs() {
  # Given: one workflow run with two jobs both named check; job 22 failed, job 33 passed
  fake_gh
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$(check_run check COMPLETED FAILURE "$job22" CI),$(check_run check COMPLETED SUCCESS "$job33" CI)]"
  # When
  ready
  # Then
  eq "line 1" "BLOCKED $url" "$(line 1)"
  eq "runs calls" "" "$(cat "$FAKE_GH/runs.calls" 2>/dev/null)"
}

t_ready_blocked_no_review_rule() {
  fake_gh; pr_json pr-view.json BLOCKED MERGEABLE "" false "[$ci_green]"
  ready
  eq exit 1 "$code"
  eq "line 1" "BLOCKED $url" "$(line 1)"
  eq "line 2" "merge state is BLOCKED" "$(line 2)"
}

t_ready_required_check_missing() {
  fake_gh; pr_json pr-view.json BLOCKED MERGEABLE REVIEW_REQUIRED false "[$ci_green]"
  required_json '["check","build"]' '[]'
  ready
  eq exit 1 "$code"
  eq "line 1" "BLOCKED $url" "$(line 1)"
  eq "line 2" "required check(s) not posted: build" "$(line 2)"
}

t_ready_ruleset_check_missing() {
  fake_gh; pr_json pr-view.json BLOCKED MERGEABLE REVIEW_REQUIRED false "[$ci_green]"
  required_json '[]' '["check","lint"]'
  ready
  eq exit 1 "$code"
  eq "line 1" "BLOCKED $url" "$(line 1)"
  eq "line 2" "required check(s) not posted: lint" "$(line 2)"
}

t_ready_required_checks_posted() {
  fake_gh; pr_json pr-view.json BLOCKED MERGEABLE REVIEW_REQUIRED false "[$ci_green,$devin_green]"
  required_json '["check"]' '["Devin Review"]'
  ready
  eq exit 0 "$code"
  eq "line 1" "READY $url (waiting for approval)" "$(line 1)"
}

t_ready_slash_base() {
  fake_gh; pr_json pr-view.json CLEAN MERGEABLE "" false "[$ci_green]"
  jq '.baseRefName = "release/1.0"' "$FAKE_GH/pr-view.json" > "$FAKE_GH/pr-view.tmp" && mv "$FAKE_GH/pr-view.tmp" "$FAKE_GH/pr-view.json"
  ready
  eq exit 0 "$code"
  eq "branch and rules calls" "api repos/acme/app/branches/release%2F1.0 api repos/acme/app/rules/branches/release%2F1.0" \
    "$(cat "$FAKE_GH/branch.args" "$FAKE_GH/rules.args" | awk '{print $1, $2}' | paste -sd' ' -)"
}

t_ready_rules_need_pro() {
  fake_gh; pr_json pr-view.json CLEAN MERGEABLE "" false "[$ci_green]"
  required_json '[]' '[]'
  printf '%s\n' '{"message":"Upgrade to GitHub Pro or make this repository public to enable this feature.","status":"403"}gh: Upgrade to GitHub Pro or make this repository public to enable this feature. (HTTP 403)' > "$FAKE_GH/rules.fail"
  ready
  eq exit 0 "$code"
  eq "line 1" "READY $url" "$(line 1)"
}

t_ready_rules_need_team() {
  fake_gh; pr_json pr-view.json CLEAN MERGEABLE "" false "[$ci_green]"
  required_json '[]' '[]'
  printf '%s\n' 'gh: Upgrade to GitHub Team or make this repository public to enable this feature. (HTTP 403)' > "$FAKE_GH/rules.fail"
  ready
  eq exit 0 "$code"
  eq "line 1" "READY $url" "$(line 1)"
}

t_ready_rules_fail() {
  fake_gh; pr_json pr-view.json CLEAN MERGEABLE "" false "[$ci_green]"
  required_json '[]' '[]'
  printf 'HTTP 502: Bad Gateway\n' > "$FAKE_GH/rules.fail"
  ready
  eq exit 1 "$code"
  eq "line 2" "gh failed: HTTP 502: Bad Gateway" "$(line 2)"
}

t_ready_draft() {
  fake_gh; pr_json pr-view.json DRAFT MERGEABLE "" true "[$ci_green]"
  ready
  eq exit 1 "$code"
  eq "line 1" "BLOCKED $url" "$(line 1)"
  eq "line 2" "draft" "$(line 2)"
}

t_ready_zero_checks() {
  fake_gh; pr_json pr-view.json CLEAN MERGEABLE "" false "[]"
  ready
  eq exit 2 "$code"
  eq "line 1" "WAITING $url" "$(line 1)"
  eq "line 2" "no checks on abc1234 yet" "$(line 2)"
}

t_ready_absent_rollup() {
  fake_gh; pr_json pr-view.json CLEAN MERGEABLE "" false null
  ready
  eq exit 2 "$code"
  eq "line 2" "no checks on abc1234 yet" "$(line 2)"
}

t_ready_bot_check_counts() {
  fake_gh; pr_json pr-view.json CLEAN MERGEABLE "" false "[$ci_green,$bugbot_neutral]"
  ready
  eq exit 0 "$code"
  eq "line 1" "READY $url" "$(line 1)"
  eq "line 2" "checks: 2 green on abc1234def5678 · open threads: 0 · merge state: CLEAN" "$(line 2)"
}

t_ready_watch_bot_then_ready() {
  # Given: Cursor Bugbot runs for two polls, then ends neutral
  fake_gh
  pr_json pr-view.1.json CLEAN MERGEABLE "" false "[$bugbot_running]"
  pr_json pr-view.2.json CLEAN MERGEABLE "" false "[$bugbot_running]"
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$bugbot_neutral]"
  # When
  ready --watch abc1234def5678 --poll-sec 1
  # Then
  eq exit 0 "$code"
  eq "line 1" "READY $url" "$(line 1)"
  eq "line 2" "checks: 1 green on abc1234def5678 · open threads: 0 · merge state: CLEAN" "$(line 2)"
}

# real_sleep: the real sleep in place of fake_gh's no-op one, for a case
# whose watch must reach its limit, which counts real time.
real_sleep() { ln -sf /bin/sleep "$T/bin/sleep"; }

# fake_clock <epoch>: a clock in $T/now that a fake date prints and a fake
# sleep moves on, in place of fake_gh's no-op sleep.
fake_clock() {
  echo "$1" > "$T/now"
  printf '#!/usr/bin/env bash\ncat "%s/now"\n' "$T" > "$T/bin/date"
  printf '#!/usr/bin/env bash\necho "$(( $(cat "%s/now") + $1 ))" > "%s/now"\n' "$T" "$T" > "$T/bin/sleep"
  chmod +x "$T/bin/date" "$T/bin/sleep"
}

# used_round <rollup>: a first watch that started at 1000 and ended READY,
# now at 2680, its window used up; pr view answers <rollup> from call 3 on.
used_round() {
  fake_gh; fake_clock 1000
  pr_json pr-view.1.json CLEAN MERGEABLE "" false "[$ci_green]"
  pr_json pr-view.2.json CLEAN MERGEABLE "" false "[$ci_green]"
  pr_json pr-view.json CLEAN MERGEABLE "" false "$1"
  ready --watch abc1234def5678 --seen "$T/round.seen"
  eq "first watch exit" 0 "$code"
  echo 2680 > "$T/now"
}

net_err='error connecting to api.github.com'

t_ready_watch_timeout() {
  # Given: Devin Review pending on every poll
  fake_gh; real_sleep; pr_json pr-view.json CLEAN MERGEABLE "" false "[$devin_pending]"
  # When
  ready --watch abc1234def5678 --settle-sec 0 --timeout-sec 2 --poll-sec 1
  # Then
  eq exit 2 "$code"
  eq "line 1" "WAITING $url" "$(line 1)"
  eq "line 2" "1 check(s) pending: Devin Review" "$(line 2)"
}

t_ready_watch_six_failures() {
  # Given: one green check, and the first six pr view calls fail on the network
  fake_gh; pr_json pr-view.json CLEAN MERGEABLE "" false "[$ci_green]"
  for n in 1 2 3 4 5 6; do printf '%s\n' "$net_err" > "$FAKE_GH/pr-view.$n.fail"; done
  # When
  ready --watch abc1234def5678 --poll-sec 1
  # Then
  eq exit 0 "$code"
  eq "line 1" "READY $url" "$(line 1)"
}

t_ready_watch_outage_limit() {
  # Given: every pr view call fails on the network
  fake_gh; real_sleep; printf '%s\n' "$net_err" > "$FAKE_GH/pr-view.fail"
  # When
  ready --watch abc1234def5678 --settle-sec 0 --poll-sec 1 --timeout-sec 2
  # Then
  eq exit 1 "$code"
  eq "line 1" "BLOCKED $url" "$(line 1)"
  eq "line 2" "gh failed: $net_err; still failing when the watch's 2 s limit passed" "$(line 2)"
}

t_ready_watch_login_expired() {
  # Given: the six-failures case, with every pr view call refused for its login
  fake_gh; pr_json pr-view.json CLEAN MERGEABLE "" false "[$ci_green]"
  printf 'gh: Bad credentials (HTTP 401)\n' > "$FAKE_GH/pr-view.fail"
  # When
  ready --watch abc1234def5678 --poll-sec 1
  # Then
  eq "line 2" "gh failed: gh: Bad credentials (HTTP 401)" "$(line 2)"
  eq "pr view calls" 1 "$(cat "$FAKE_GH/pr-view.calls")"
}

t_ready_watch_verdict_read_fails() {
  # Given: one green check; the first read after the watch fails on the network
  fake_gh; pr_json pr-view.json CLEAN MERGEABLE "" false "[$ci_green]"
  printf '%s\n' "$net_err" > "$FAKE_GH/pr-view.2.fail"
  # When
  ready --watch abc1234def5678 --poll-sec 1
  # Then
  eq exit 0 "$code"
  eq "line 1" "READY $url" "$(line 1)"
  eq "pr view calls" 3 "$(cat "$FAKE_GH/pr-view.calls")"
}

t_ready_watch_settle_counts() {
  # Given: Devin Review pending on every poll
  fake_gh; real_sleep; pr_json pr-view.json CLEAN MERGEABLE "" false "[$devin_pending]"
  # When
  ready --watch abc1234def5678 --settle-sec 2 --poll-sec 1 --timeout-sec 2
  # Then: one poll after the settle wait used the limit, then the verdict read
  eq exit 2 "$code"
  eq "pr view calls" 2 "$(cat "$FAKE_GH/pr-view.calls")"
}

t_ready_watch_wait_ends_at_limit() {
  # Given: a real sleep that writes each argument; Devin Review pending on every poll
  fake_gh
  printf '#!/usr/bin/env bash\necho "$1" >> "%s/sleep.args"\nexec /bin/sleep "$1"\n' "$T" > "$T/bin/sleep"
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$devin_pending]"
  # When
  ready --watch abc1234def5678 --settle-sec 0 --poll-sec 10 --timeout-sec 3
  # Then: the wait after the first poll is the time left, not --poll-sec
  eq "first wait within the limit" yes "$([ "$(sed -n 2p "$T/sleep.args")" -le 3 ] && echo yes || echo no)"
}

t_ready_watch_poll_leading_zero() {
  # Given: a sleep that writes each argument; Devin Review pending, then green
  fake_gh
  printf '#!/usr/bin/env bash\necho "$1" >> "%s/sleep.args"\n' "$T" > "$T/bin/sleep"
  pr_json pr-view.1.json CLEAN MERGEABLE "" false "[$devin_pending]"
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$devin_green]"
  # When
  ready --watch abc1234def5678 --settle-sec 0 --poll-sec 08
  # Then
  eq "wait after the first poll" 8 "$(sed -n 2p "$T/sleep.args")"
}

# check_run <name> <status> <conclusion> <url> [<workflow>] [<startedAt>]: one check run of the rollup.
check_run() {
  jq -cn --arg n "$1" --arg s "$2" --arg c "$3" --arg u "$4" --arg w "${5:-}" --arg t "${6:-}" \
    '{__typename: "CheckRun", name: $n, status: $s, conclusion: (if $c == "" then null else $c end), detailsUrl: $u, workflowName: $w}
    + (if $t == "" then {} else {startedAt: $t} end)'
}

# job_json <failed step>: an Actions job answer with one green and one failed step.
job_json() {
  jq -n --arg f "$1" '{id: 22, steps: [{name: "Set up", conclusion: "success"}, {name: $f, conclusion: "failure"}]}' > "$FAKE_GH/job.json"
}

job22="https://github.com/acme/app/actions/runs/11/job/22"
job33="https://github.com/acme/app/actions/runs/11/job/33"
job44="https://github.com/acme/app/actions/runs/12/job/44"

# runs_json <run>=<workflow>...: the workflow runs on the head, each run id with
# the id of its workflow file.
runs_json() {
  printf '%s\n' "$@" | jq -Rn '{workflow_runs: [inputs | split("=") | {id: (.[0] | tonumber), workflow_id: (.[1] | tonumber)}]}' > "$FAKE_GH/runs.json"
}

t_ready_watch_red_with_step() {
  # Given: test is red on two polls while Devin Review runs, then Devin Review ends green
  fake_gh; job_json "Run tests"
  red="$(check_run test COMPLETED FAILURE "$job22" CI)"
  pr_json pr-view.1.json CLEAN MERGEABLE "" false "[$red,$devin_pending]"
  pr_json pr-view.2.json CLEAN MERGEABLE "" false "[$red,$devin_pending]"
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$red,$devin_green]"
  # When
  ready --watch abc1234def5678 --poll-sec 1
  # Then
  eq exit 1 "$code"
  eq "line 1" "RED test · workflow CI · step Run tests · FAILURE · $job22" "$(line 1)"
  eq "line 2" "BLOCKED $url" "$(line 2)"
  eq "line 3" "1 check(s) red: test" "$(line 3)"
  eq "job calls" 1 "$(cat "$FAKE_GH/job.calls")"
}

t_ready_watch_replaced_cancel_not_red() {
  # Given: a run cancelled by a newer run of the same check, which passed
  fake_gh; runs_json 11=5 12=5
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$(check_run check COMPLETED CANCELLED "$job22" CI 2026-12-14T10:00:00Z),$(check_run check COMPLETED SUCCESS "$job44" CI 2026-12-14T10:05:00Z)]"
  # When
  ready --watch abc1234def5678 --poll-sec 1
  # Then
  eq "line 1" "READY $url" "$(line 1)"
}

t_ready_watch_new_thread() {
  # Given: no thread on the first poll, then one; Devin Review runs, then ends green
  fake_gh
  jq -n '{data: {repository: {pullRequest: {reviewThreads:
    {pageInfo: {hasNextPage: false, endCursor: null}, nodes: []}}}}}' > "$FAKE_GH/graphql.1.json"
  threads_json '[{"id":"T1","isResolved":false,"path":"a.sh","line":3,"opener":{"nodes":[{"body":"fix this"}]},"latest":{"nodes":[{"author":{"login":"reviewer"},"body":"fix this"}]}}]'
  pr_json pr-view.1.json CLEAN MERGEABLE "" false "[$devin_pending]"
  pr_json pr-view.2.json CLEAN MERGEABLE "" false "[$devin_pending]"
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$devin_green]"
  # When
  ready --watch abc1234def5678 --poll-sec 1
  # Then
  eq exit 1 "$code"
  eq "line 1" "THREAD T1 a.sh:3 last=reviewer :: fix this" "$(line 1)"
  eq "line 2" "BLOCKED $url" "$(line 2)"
  eq "line 3" "1 review thread(s) wait for the author" "$(line 3)"
  eq "line 4" "T1 a.sh:3 last=reviewer :: fix this" "$(line 4)"
}

t_ready_watch_past_red() {
  # Given: Cursor Bugbot red while the test check still runs, then test ends green
  fake_gh
  pr_json pr-view.1.json CLEAN MERGEABLE "" false "[$bugbot_red,{\"__typename\":\"CheckRun\",\"name\":\"test\",\"status\":\"IN_PROGRESS\",\"conclusion\":null}]"
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$bugbot_red,$ci_green]"
  # When
  ready --watch abc1234def5678 --poll-sec 1
  # Then
  eq exit 1 "$code"
  eq "line 1" "RED Cursor Bugbot · workflow - · step - · FAILURE · -" "$(line 1)"
  eq "line 3" "1 check(s) red: Cursor Bugbot" "$(line 3)"
  eq "pr view calls" 3 "$(cat "$FAKE_GH/pr-view.calls")"
}

t_ready_watch_red_when_threads_fail() {
  # Given: test is red while Devin Review runs, and the thread list fails on every poll
  fake_gh; real_sleep; job_json "Run tests"
  printf 'HTTP 502: Bad Gateway\n' > "$FAKE_GH/graphql.fail"
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$(check_run test COMPLETED FAILURE "$job22" CI),$devin_pending]"
  # When
  ready --watch abc1234def5678 --settle-sec 0 --poll-sec 1 --timeout-sec 2
  # Then
  eq "line 1" "RED test · workflow CI · step Run tests · FAILURE · $job22" "$(line 1)"
  eq "line 2" "BLOCKED $url" "$(line 2)"
  eq "line 3" "gh failed: HTTP 502: Bad Gateway; still failing when the watch's 2 s limit passed" "$(line 3)"
}

# A review tool's summary comment, as Codex posts one: Running at first,
# then edited to Completed.
codex_running='[{"id":9,"user":{"login":"chatgpt-codex-connector[bot]"},"updated_at":"2026-12-03T03:42:13Z","body":"<!-- state --><summary>Codex Review Summary: Running</summary>"}]'
codex_done='[{"id":9,"user":{"login":"chatgpt-codex-connector[bot]"},"updated_at":"2026-12-03T03:45:48Z","body":"<!-- state --><summary>Codex Review Summary: ✅ Completed</summary>"}]'

t_ready_watch_comment_edited() {
  # Given: a check runs on the first poll while the comment says Running; then
  # the check is green and the comment is edited to Completed
  fake_gh
  pr_json pr-view.1.json CLEAN MERGEABLE "" false "[$ci_pending]"
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$ci_green]"
  printf '%s\n' "$codex_running" > "$FAKE_GH/issue-comments.1.json"
  printf '%s\n' "$codex_done" > "$FAKE_GH/issue-comments.json"
  # When
  ready --watch abc1234def5678 --poll-sec 1
  # Then
  eq exit 0 "$code"
  has "new sign" "SIGN comment chatgpt-codex-connector[bot] · new · 9 · 2026-12-03T03:42:13Z :: Codex Review Summary: Running" "$out"
  has "edited sign" "SIGN comment chatgpt-codex-connector[bot] · edited · 9 · 2026-12-03T03:45:48Z :: Codex Review Summary: ✅ Completed" "$out"
}

t_ready_watch_review_and_emoji() {
  # Given: a green check, one review, and one emoji on the PR
  fake_gh; pr_json pr-view.json CLEAN MERGEABLE "" false "[$ci_green]"
  printf '%s\n' '[{"id":5,"user":{"login":"devin-ai-integration[bot]"},"state":"COMMENTED","submitted_at":"2026-12-03T03:44:00Z","body":"Found 1 issue"}]' > "$FAKE_GH/reviews.json"
  printf '%s\n' '[{"id":3,"user":{"login":"chatgpt-codex-connector[bot]"},"content":"+1","created_at":"2026-12-03T03:45:51Z"}]' > "$FAKE_GH/reactions.json"
  # When
  ready --watch abc1234def5678 --poll-sec 1
  # Then
  has "review sign" "SIGN review devin-ai-integration[bot] · COMMENTED · 5 · 2026-12-03T03:44:00Z :: Found 1 issue" "$out"
  has "emoji sign" "SIGN reaction chatgpt-codex-connector[bot] · +1 · 2026-12-03T03:45:51Z" "$out"
}

t_ready_watch_skips_me() {
  # Given: the comment case, with each comment written by the driver, author
  fake_gh
  pr_json pr-view.1.json CLEAN MERGEABLE "" false "[$ci_pending]"
  pr_json pr-view.json CLEAN MERGEABLE "" false "[$ci_green]"
  printf '%s\n' "${codex_running//chatgpt-codex-connector\[bot\]/author}" > "$FAKE_GH/issue-comments.1.json"
  printf '%s\n' "${codex_done//chatgpt-codex-connector\[bot\]/author}" > "$FAKE_GH/issue-comments.json"
  # When
  ready --watch abc1234def5678 --poll-sec 1
  # Then
  lacks "own comment" "SIGN comment" "$out"
}

t_ready_watch_seen_twice() {
  # Given: a green check and the Completed comment
  fake_gh; pr_json pr-view.json CLEAN MERGEABLE "" false "[$ci_green]"
  printf '%s\n' "$codex_done" > "$FAKE_GH/issue-comments.json"
  # When: the same watch runs twice with one --seen file
  ready --watch abc1234def5678 --poll-sec 1 --seen "$T/round.seen"
  first="$out"
  ready --watch abc1234def5678 --poll-sec 1 --seen "$T/round.seen"
  # Then
  has "first run" "SIGN comment chatgpt-codex-connector[bot] · new · 9" "$first"
  lacks "second run" "SIGN comment" "$out"
}

t_ready_watch_until_sign() {
  # Given: a green check; a first watch saw the comment at Running; the next
  # poll still shows Running, the one after shows the edit, and a later poll
  # adds another comment
  fake_gh; pr_json pr-view.json CLEAN MERGEABLE "" false "[$ci_green]"
  printf '%s\n' "$codex_running" > "$FAKE_GH/issue-comments.1.json"
  printf '%s\n' "$codex_running" > "$FAKE_GH/issue-comments.2.json"
  printf '%s\n' "$codex_done" > "$FAKE_GH/issue-comments.3.json"
  jq -c '. + [{"id":10,"user":{"login":"reviewer"},"updated_at":"2026-12-03T03:50:00Z","body":"later"}]' <<<"$codex_done" > "$FAKE_GH/issue-comments.json"
  ready --watch abc1234def5678 --poll-sec 1 --seen "$T/round.seen"
  # When
  ready --watch abc1234def5678 --settle-sec 0 --poll-sec 1 --until-sign --seen "$T/round.seen"
  # Then
  has "edit" "SIGN comment chatgpt-codex-connector[bot] · edited · 9 · 2026-12-03T03:45:48Z :: Codex Review Summary: ✅ Completed" "$out"
  lacks "old sign" "· new · 9 ·" "$out"
  lacks "later sign" "· 10 ·" "$out"
}

t_ready_watch_window_used_up() {
  # Given: a first watch's window used up; Devin Review pending on the next
  # two reads, then a red check
  used_round "[$ci_red]"
  pr_json pr-view.3.json CLEAN MERGEABLE "" false "[$devin_pending]"
  pr_json pr-view.4.json CLEAN MERGEABLE "" false "[$devin_pending]"
  # When
  ready --watch abc1234def5678 --seen "$T/round.seen" --until-sign
  # Then: no settle and no poll
  eq "exit, line 2, and clock" "2|1 check(s) pending: Devin Review|2680" "$code|$(line 2)|$(cat "$T/now")"
}

t_ready_watch_full_starts_fresh() {
  # Given: a first watch's window used up; Devin Review pending on the next
  # read, then green
  used_round "[$ci_green]"
  pr_json pr-view.3.json CLEAN MERGEABLE "" false "[$devin_pending]"
  # When
  ready --watch abc1234def5678 --seen "$T/round.seen"
  # Then: a full minute of settle, one poll, one wait
  eq "exit, line 1, and clock" "0|READY $url|2800" "$code|$(line 1)|$(cat "$T/now")"
}

t_ready_watch_extend_fresh_window() {
  # Given: a first watch's window used up; Devin Review pending on every
  # later read
  used_round "[$devin_pending]"
  # When
  ready --watch abc1234def5678 --seen "$T/round.seen" --extend
  # Then: no settle, then a fresh window from 2680
  eq "exit and clock" "2|4360" "$code|$(cat "$T/now")"
}

t_ready_watch_extend_twice_stops() {
  # Given: a round extended once
  used_round "[$devin_pending]"
  ready --watch abc1234def5678 --seen "$T/round.seen" --extend
  eq "first extend exit" 2 "$code"
  # When
  ready --watch abc1234def5678 --seen "$T/round.seen" --extend
  # Then
  eq "exit" 64 "$code"
  has "stderr" "stop: --extend is once per round" "$err"
}

cases=(
  "ready-pr: CLEAN reads READY|t_ready_clean"
  "ready-pr: a gh hint on stderr still reads READY|t_ready_gh_hint"
  "ready-pr: BEHIND reads READY|t_ready_behind"
  "ready-pr: DIRTY reads BLOCKED|t_ready_dirty"
  "ready-pr: a review bot's pending check reads WAITING with its name|t_ready_bot_pending"
  "ready-pr: a thread waiting for the author reads BLOCKED with its line|t_ready_thread_waits"
  "ready-pr: a thread with a Resolved reply that is still open reads BLOCKED|t_ready_marker_thread_waits"
  "ready-pr: a resolved thread reads READY|t_ready_resolved_thread_done"
  "ready-pr: BLOCKED waiting for approval reads READY|t_ready_blocked_waiting_approval"
  "ready-pr: BLOCKED with changes requested reads BLOCKED|t_ready_blocked_changes_requested"
  "ready-pr: BLOCKED with a red check reads BLOCKED|t_ready_blocked_red_check"
  "ready-pr: a cancelled run with a newer green run reads READY|t_ready_replaced_cancel_not_red"
  "ready-pr: a newer red run after a green one reads BLOCKED|t_ready_newer_failure_red"
  "ready-pr: a newer run still running after a cancel reads WAITING|t_ready_newer_run_pending"
  "ready-pr: same-named checks of two workflows count apart|t_ready_same_name_two_workflows"
  "ready-pr: same-named checks of two outside apps count apart|t_ready_same_name_two_apps"
  "ready-pr: a run cancelled before it started, then a green run, reads READY|t_ready_unstarted_cancel_not_red"
  "ready-pr: an older run that started last does not hide a newer red run|t_ready_late_start_older_run"
  "ready-pr: an older run still running does not hide a newer red run|t_ready_older_run_still_running"
  "ready-pr: same-named checks of two workflow files count apart|t_ready_same_name_two_files"
  "ready-pr: same-named jobs of one workflow run count apart|t_ready_same_name_two_jobs"
  "ready-pr: BLOCKED with no review rule reads BLOCKED|t_ready_blocked_no_review_rule"
  "ready-pr: a required check not posted reads BLOCKED|t_ready_required_check_missing"
  "ready-pr: a ruleset check not posted reads BLOCKED|t_ready_ruleset_check_missing"
  "ready-pr: required checks all posted reads READY (waiting for approval)|t_ready_required_checks_posted"
  "ready-pr: a base with a slash is encoded in the required checks calls|t_ready_slash_base"
  "ready-pr: no rulesets on a free private repo reads READY|t_ready_rules_need_pro"
  "ready-pr: no rulesets on a free organization's private repo reads READY|t_ready_rules_need_team"
  "ready-pr: a failed rules call reads BLOCKED|t_ready_rules_fail"
  "ready-pr: a draft reads BLOCKED|t_ready_draft"
  "ready-pr: zero checks reads WAITING|t_ready_zero_checks"
  "ready-pr: an absent rollup is zero checks|t_ready_absent_rollup"
  "ready-pr: a review bot's check run counts like any check|t_ready_bot_check_counts"
  "ready-pr: --watch waits for a bot check, then READY|t_ready_watch_bot_then_ready"
  "ready-pr: --watch past the timeout names the pending check|t_ready_watch_timeout"
  "ready-pr: --watch goes on through six failed calls|t_ready_watch_six_failures"
  "ready-pr: --watch stops at its limit while gh keeps failing|t_ready_watch_outage_limit"
  "ready-pr: --watch stops at once on an expired login|t_ready_watch_login_expired"
  "ready-pr: --watch reads the verdict again after a failed read|t_ready_watch_verdict_read_fails"
  "ready-pr: --watch counts the settle time in its limit|t_ready_watch_settle_counts"
  "ready-pr: --watch waits no longer than the time left|t_ready_watch_wait_ends_at_limit"
  "ready-pr: --poll-sec 08 reads as 8 seconds|t_ready_watch_poll_leading_zero"
  "ready-pr: --watch prints a red check with its workflow and failed step, once|t_ready_watch_red_with_step"
  "ready-pr: --watch prints no red line for a run a newer green run replaced|t_ready_watch_replaced_cancel_not_red"
  "ready-pr: --watch prints a new thread when it appears|t_ready_watch_new_thread"
  "ready-pr: --watch goes on past a red check until none is pending|t_ready_watch_past_red"
  "ready-pr: --watch prints a red check when the thread list fails|t_ready_watch_red_when_threads_fail"
  "ready-pr: --watch prints a comment sign, then its edit|t_ready_watch_comment_edited"
  "ready-pr: --watch prints review and emoji signs|t_ready_watch_review_and_emoji"
  "ready-pr: --watch prints no sign of its own driver|t_ready_watch_skips_me"
  "ready-pr: --watch with the same --seen file prints no sign twice|t_ready_watch_seen_twice"
  "ready-pr: --watch started again ends at the next sign|t_ready_watch_until_sign"
  "ready-pr: a rerun with --until-sign ends when its window is used up|t_ready_watch_window_used_up"
  "ready-pr: a full watch on a used-up window starts a fresh one|t_ready_watch_full_starts_fresh"
  "ready-pr: --extend gives the round one fresh window|t_ready_watch_extend_fresh_window"
  "ready-pr: a second --extend in a round stops|t_ready_watch_extend_twice_stops"
)
