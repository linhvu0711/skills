# orchestrate.sh: the cases for core/orchestrator's orchestrate.sh, the check script
# and the one writer of a run's state file, seen through the fake gh and a
# fake t3. tests/run.sh sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

F="$here/../../../core/orchestrator/orchestrate.sh"

# fs_setup: a fresh temp folder T, the fake gh (its `repo view` names main),
# one checkout of acme/app at $T/dev/app, and a fake t3 in $T/bin. t3's
# `thread list --project <path>` prints $T/t3-threads.<folder name>.json when
# that file exists, else $T/t3-threads.json, or fails with the text of
# $T/t3.fail when that file exists, or when $T/no-project lists the path.
# Its `project add <path>` logs `project add <path>` to $T/t3.log and takes
# the path off $T/no-project. Its `thread send` adds its arguments as
# one line to $T/t3-sends.log, or fails with the text of $T/t3-send.fail
# when that file exists. Issues go in with fs_issue.
fs_setup() {
  T="$(cd "$(mktemp -d)" && pwd -P)"
  fake_gh
  printf '{"defaultBranchRef":{"name":"main"},"nameWithOwner":"acme/app"}\n' > "$FAKE_GH/repo-view.json"
  echo '[]' > "$FAKE_GH/label-list.json"
  git init -q -b main "$T/dev/app"
  # A Catch-up move rebases in this checkout, so git needs a committer here;
  # Linux, unlike macOS, guesses none from the host.
  git -C "$T/dev/app" config user.email t@example.invalid; git -C "$T/dev/app" config user.name t
  git -C "$T/dev/app" commit -q --allow-empty -m init
  git -C "$T/dev/app" remote add origin https://github.com/acme/app.git
  cat > "$T/bin/t3" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
case "$1 $2" in
  "thread list")
    if [ -e "$FAKE_T3_DIR/t3.fail" ]; then cat "$FAKE_T3_DIR/t3.fail" >&2; exit 1; fi
    if grep -qxF "$4" "$FAKE_T3_DIR/no-project" 2>/dev/null; then echo "no project at $4" >&2; exit 1; fi
    f="$FAKE_T3_DIR/t3-threads.$(basename "$4").json"; [ -f "$f" ] || f="$FAKE_T3_DIR/t3-threads.json"
    cat "$f" ;;
  "project add")
    echo "project add $3" >> "$FAKE_T3_DIR/t3.log"
    grep -vxF "$3" "$FAKE_T3_DIR/no-project" > "$FAKE_T3_DIR/no-project.new" || true
    mv "$FAKE_T3_DIR/no-project.new" "$FAKE_T3_DIR/no-project" ;;
  "thread send") if [ -e "$FAKE_T3_DIR/t3-send.fail" ]; then cat "$FAKE_T3_DIR/t3-send.fail" >&2; exit 1; fi; echo "$*" >> "$FAKE_T3_DIR/t3-sends.log" ;;
  *) printf 'fake t3: no route for %s\n' "$*" >&2; exit 2 ;;
esac
EOF
  chmod +x "$T/bin/t3"
  echo '[]' > "$T/t3-threads.json"
  echo https://github.com/acme/app/issues/42 > "$FAKE_GH/issue-edit.json"
  : > "$FAKE_GH/issue-comment.json"
  mkdir -p "$T/issues"
  export FAKE_T3_DIR="$T"
}

# fs_issue <n> <state> <labels> [blocked-by] [prs] [subs] [title] [body]: issue #n
# in the GraphQL answer of acme/app, or of acme/$FS_REPO when that is set, its
# labels in the Label store.
# <labels> is a JSON list of names; the rest are JSON lists of nodes, empty
# when left out. A blocker or sub-issue node with no repository is in the
# issue's repo. The title is "Export orders" unless given; the body is empty.
fs_issue() {
  local title="${7:-Export orders}" dir="$T/issues${FS_REPO:+-$FS_REPO}"
  mkdir -p "$dir"
  # shellcheck disable=SC2046 # each label is one word
  fake_labels "acme/${FS_REPO:-app}" "$1" $(jq -r '.[]' <<<"$3")
  jq -cn --argjson n "$1" --arg s "$2" --argjson b "${4:-[]}" \
    --argjson p "${5:-[]}" --argjson u "${6:-[]}" --arg t "$title" --arg body "${8:-}" --arg repo "acme/${FS_REPO:-app}" \
    'def inrepo: map(.repository //= {nameWithOwner: $repo});
     {number: $n, title: $t, state: $s, body: $body, createdAt: "2026-10-01T00:00:00Z",
      subIssues: {nodes: ($u | inrepo)},
      blockedBy: {nodes: ($b | inrepo)}, closedByPullRequestsReferences: {nodes: $p}}' > "$dir/$1.json"
  jq -s '{data: {repository: (map({key: "i\(.number)", value: .}) | from_entries)}}' "$dir"/*.json \
    > "$FAKE_GH/graphql${FS_REPO:+.$FS_REPO}.json"
}

# fs_in <thread> <command> <owner/repo> <args...>: orchestrate.sh from T, inside
# T3 Code, said in that thread, with the search root, the repo map, and
# the orchestrator home inside T.
fs_in() {
  local th="$1" c="$2" r="$3"
  shift 3
  case "$c" in start|resume) set -- --harness "${FS_HARNESS:-claude}" "$@" ;; esac
  cd "$T"
  run env MODEL_TIERS="$tests_dir/fixtures/model-tiers.md" T3CODE_CLI_PATH="$T/bin/t3" KICKOFF_DEV_ROOT="$T/dev" KICKOFF_REPO_MAP="$T/map.tsv" \
    ORCHESTRATE_HOME="$T/orchestrate" GIT_ALLOW_PROTOCOL=file bash "$F" "$c" "$r" --thread "$th" "$@"
}

# fs_go <command> <owner/repo> <args...>: the command said in the lead thread f1.
fs_go() { fs_in f1 "$@"; }

# fs_start <n>...: a run of these issues, named after the first.
fs_start() {
  fs_go start acme/app --skill ship-set --name "#$1" --env e1 "$@"
  eq "start exit" 0 "$code"
}

# fs_state [jq flags] <jq>: the jq filter on the newest run's state file.
fs_state() { jq -c "$@" "$(ls -1d "$T"/orchestrate/acme-app/*/ | sort | tail -1)state.json"; }

# fs_run: the newest run's folder, with no slash at the end.
fs_run() { ls -1d "$T"/orchestrate/acme-app/*/ | sort | tail -1 | sed 's#/$##'; }

# fs_board [jq flags] <jq>: the jq filter on the newest run's board.json.
fs_board() { jq -c "$@" "$(fs_run)/board.json"; }

# fs_store <n>...: the issues' labels in the store for acme/app, as show
# prints them.
fs_store() { python3 "$here/../../../core/github/label_store.py" show acme/app "$@"; }

# fs_remote: a bare repo $T/remote.git made from the checkout, which the
# checkout's GitHub origin URL now reaches, and a second clone $T/other to
# push from.
fs_remote() {
  git clone -q --bare "$T/dev/app" "$T/remote.git"
  git -C "$T/dev/app" config url."$T/remote.git".insteadOf https://github.com/acme/app.git
  git -C "$T/dev/app" fetch -q origin
  git clone -q "$T/remote.git" "$T/other"
}

# fs_push <file> <text>: a commit in $T/other that writes the file, pushed to main.
fs_push() {
  printf '%s\n' "$2" > "$T/other/$1"
  git -C "$T/other" add "$1"
  git -C "$T/other" -c user.email=t@example.invalid -c user.name=t commit -q -m "$2"
  git -C "$T/other" push -q origin main
}

# fs_short <dir> <rev>: the 7-character SHA of the rev.
fs_short() { git -C "$1" rev-parse --short=7 "$2"; }

# fs_fast_forwarded <was>: sync exited 0 and moved app's main from <was> to
# the tip of $T/other's main.
fs_fast_forwarded() {
  eq exit 0 "$code"
  eq stdout "app: main fast-forwarded $1..$(fs_short "$T/other" main)" "$out"
}

# fs_two_prs <created-at>: a run of #42 started 2026-10-28T12:00:00Z, with two
# open PRs: #43 from 2026-10-27T09:00:00Z and #44 from <created-at>.
fs_two_prs() {
  local a='{"number":43,"url":"https://github.com/acme/app/pull/43","state":"OPEN","createdAt":"2026-10-27T09:00:00Z","body":""}'
  local b; b="$(jq -nc --arg at "$1" '{number: 44, url: "https://github.com/acme/app/pull/44", state: "OPEN", createdAt: $at, body: ""}')"
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]' '[]' "[$a,$b]"; fs_prs "$a" "$b"; fs_start 42; fs_at 2026-10-28T12:00:00Z
}

# fs_origin_ahead: a run of #42 whose origin main is one commit ahead of the
# checkout's main.
fs_origin_ahead() { fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42; fs_remote; fs_push a.txt one; }

# fs_edit_in_the_way: a run of #42 synced to origin's a.txt "one"; origin then
# writes "two", and the checkout has an edit "mine" to a.txt, not committed.
fs_edit_in_the_way() {
  fs_origin_ahead; fs_go sync acme/app
  fs_push a.txt two
  printf 'mine\n' > "$T/dev/app/a.txt"
}

t_fs_start_writes_run() {
  # Given: #42 "Export orders", open, size/L
  fs_setup; fs_issue 42 OPEN '["size/L","difficulty/medium"]'
  # When
  fs_go start acme/app --skill ship-set --name "#42" --env e1 42
  # Then
  eq exit 0 "$code"
  eq runs 1 "$(ls -1 "$T/orchestrate/acme-app" | wc -l | tr -d ' ')"
  eq state '{"set":["acme/app#42"],"status":"running","every":5,"threads":[]}' "$(fs_state '{set, status, every: .timer.every, threads}')"
}

t_fs_start_uses_default_home() {
  # Given: #42 "Export orders", open, size/L; ORCHESTRATE_HOME unset, HOME is T
  fs_setup; fs_issue 42 OPEN '["size/L","difficulty/medium"]'
  # When
  cd "$T"
  run env -u ORCHESTRATE_HOME MODEL_TIERS="$tests_dir/fixtures/model-tiers.md" HOME="$T" T3CODE_CLI_PATH="$T/bin/t3" KICKOFF_DEV_ROOT="$T/dev" KICKOFF_REPO_MAP="$T/map.tsv" \
    GIT_ALLOW_PROTOCOL=file bash "$F" start acme/app --thread f1 --skill ship-set --name "#42" --env e1 --harness claude 42
  # Then
  eq runs 1 "$(ls -1 "$T/.config/ship-runs/acme-app" 2>/dev/null | wc -l | tr -d ' ')"
}

t_fs_ticket_starts_ship() {
  # Given: a run of #42, open, size/L, no blocker, no PR
  fs_setup; fs_issue 42 OPEN '["size/L","difficulty/medium"]'; fs_start 42
  # When
  fs_go check acme/app
  # Then
  eq exit 0 "$code"
  has stdout '"command":"ship","mode":"","model":"claude-opus-5-5","model_from":"default","effort":"high","effort_from":"default"' "$out"
  has stdout '"message":"$ship --here #42"' "$out"
  has stdout '"thread_title":"#42 Export orders"' "$out"
  lacks stdout '"runtime_mode"' "$out"
}

t_fs_second_check_starts_nothing() {
  # Given: a run of #42, size/L, checked once
  fs_setup; fs_issue 42 OPEN '["size/L","difficulty/medium"]'; fs_start 42
  fs_go check acme/app
  # When
  fs_go check acme/app
  # Then
  has stdout '"starts":[]' "$out"
  eq threads '[{"ref":"acme/app#42","stage":"ticket","status":"pending"}]' "$(fs_state '[.threads[] | {ref, stage, status}]')"
}

t_fs_recorded_thread_not_again() {
  # Given: #42's ticket thread t42 started and running
  fs_setup; fs_issue 42 OPEN '["size/L","difficulty/medium"]'; fs_start 42
  fs_go check acme/app
  fs_go started acme/app 42 ticket t42 "[#42 Export orders](t3-thread://v1/t42)"
  eq "started exit" 0 "$code"
  echo '[{"threadId":"t42","status":"running"}]' > "$T/t3-threads.json"
  # When
  fs_go check acme/app
  # Then
  has stdout '"starts":[]' "$out"
  has stdout '"thread":"t42","thread_status":"running"' "$out"
}

# fs_at <iso>: the run's start time, set by hand so a PR's date is before or
# after it.
fs_at() {
  local f; f="$(ls -1d "$T"/orchestrate/acme-app/*/ | sort | tail -1)state.json"
  jq --arg at "$1" '.started_at = $at' "$f" > "$f.new" && mv "$f.new" "$f"
}

# fs_record <n> <stage> <thread> [command] [at]: a started thread record, as
# `started` writes, with the command and claim time a check gives it.
fs_record() {
  local f; f="$(ls -1d "$T"/orchestrate/acme-app/*/ | sort | tail -1)state.json"
  jq --argjson n "$1" --arg s "$2" --arg id "$3" --arg cmd "${4:-}" --arg at "${5:-}" \
    '.threads += [{ref: "acme/app#\($n)", stage: $s, thread: $id, link: "[i\($n)](t3-thread://v1/\($id))", status: "started", why: null}
      + (if $cmd == "" then {} else {command: $cmd} end) + (if $at == "" then {} else {at: $at} end)]' \
    "$f" > "$f.new" && mv "$f.new" "$f"
}

# fs_set_state [jq flags] <jq program>: change the newest run's state, as a run from an
# older orchestrate.sh left it.
fs_set_state() {
  local f; f="$(ls -1d "$T"/orchestrate/acme-app/*/ | sort | tail -1)state.json"
  jq "$@" "$f" > "$f.new" && mv "$f.new" "$f"
}

# fs_prs <node>...: the GraphQL answer for #42's closing PRs, kept in
# the same graphql.json as the issues.
fs_prs() {
  jq --argjson p "[$(IFS=,; printf '%s' "$*")]" '.data.repository.issue = {closedByPullRequestsReferences: {nodes: $p}}' \
    "$FAKE_GH/graphql.json" > "$FAKE_GH/graphql.new" && mv "$FAKE_GH/graphql.new" "$FAKE_GH/graphql.json"
}

t_fs_seed_starts_grill() {
  # Given: a run of #42, open, labelled seed, started from Codex
  fs_setup; fs_issue 42 OPEN '["seed"]'; FS_HARNESS=codex fs_start 42
  # When
  fs_go check acme/app
  # Then
  has stdout '"command":"grill","mode":"","model":"gpt-6.2-astra","model_from":"default","effort":"high"' "$out"
  has stdout '"message":"$grill --here #42"' "$out"
}

t_fs_bug_starts_triage() {
  # Given: a run of #42, open, labelled bug
  fs_setup; fs_issue 42 OPEN '["bug"]'; fs_start 42
  # When
  fs_go check acme/app
  # Then
  has stdout '"command":"triage"' "$out"
  has stdout '"message":"$triage --here #42"' "$out"
}

t_fs_old_pr_starts_ready_pr() {
  # Given: a run from 2026-10-28T12:00:00Z; #42 size/S with open PR 43 from the day before
  local pr='{"number":43,"url":"https://github.com/acme/app/pull/43","state":"OPEN","createdAt":"2026-10-27T09:00:00Z","body":""}'
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]' '[]' "[$pr]"; fs_prs "$pr"; fs_start 42; fs_at 2026-10-28T12:00:00Z
  # When
  fs_go check acme/app
  # Then
  has stdout '"command":"ready-pr"' "$out"
  has stdout '"message":"$ready-pr --here #43"' "$out"
  has stdout '"stage":"pr"' "$out"
}

t_fs_new_pr_starts_nothing() {
  # Given: a run from 2026-10-28T12:00:00Z; #42's ticket thread t42 opened PR 43 at 13:00
  local pr='{"number":43,"url":"https://github.com/acme/app/pull/43","state":"OPEN","createdAt":"2026-10-28T13:00:00Z","body":""}'
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]' '[]' "[$pr]"; fs_start 42; fs_at 2026-10-28T12:00:00Z; fs_record 42 ticket t42
  # When
  fs_go check acme/app
  # Then
  has stdout '"starts":[]' "$out"
  has stdout '"stage":"ticket"' "$out"
}

# fs_conflict <n> <pr> <mergeable> <head>: issue #n, size/S, with open PR
# <pr> opened after the run start of fs_at 2026-10-28T12:00:00Z, so its
# stage stays ticket.
fs_conflict() {
  local pr
  pr="$(jq -cn --argjson p "$2" --arg m "$3" --arg h "$4" \
    '{number: $p, url: "https://github.com/acme/app/pull/\($p)", state: "OPEN", createdAt: "2026-10-28T13:00:00Z", body: "", mergeable: $m, headRefOid: $h}')"
  fs_issue "$1" OPEN '["size/S","difficulty/easy"]' '[]' "[$pr]"
}

# fs_conflict_run: #42 with PR 43 CONFLICTING at aaa111, and #42's ticket
# thread t42 finished its turn.
fs_conflict_run() {
  fs_setup; fs_conflict 42 43 CONFLICTING aaa111; fs_start 42; fs_at 2026-10-28T12:00:00Z; fs_record 42 ticket t42 ship
  echo '[{"threadId":"t42","status":"completed"}]' > "$T/t3-threads.json"
}

t_fs_conflict_listed() {
  # Given: #42's PR 43 conflicts at aaa111, and thread t42 is completed
  fs_conflict_run
  # When
  fs_go watch acme/app --once
  # Then
  eq exit 0 "$code"
  eq line '[{"ref":"acme/app#42","pr":43,"thread":"t42"}]' "$(jq -c .sent <<<"$out")"
  eq sends "thread send t42 \$ready-pr --here https://github.com/acme/app/pull/43" "$(fs_sends)"
  eq state '[{"ref":"acme/app#42","pr":43,"head":"aaa111","thread":"t42"}]' "$(fs_state '[.conflicts[] | {ref, pr, head, thread}]')"
}

t_fs_conflict_once_per_head() {
  # Given: the conflict of PR 43 at aaa111 sent by one watcher check
  fs_conflict_run; fs_go watch acme/app --once
  # When
  fs_go watch acme/app --once
  # Then
  eq line '[]' "$(jq -c .sent <<<"$out")"
  eq state 1 "$(fs_state '.conflicts | length')"
  eq sends "thread send t42 \$ready-pr --here https://github.com/acme/app/pull/43" "$(fs_sends)"
}

t_fs_conflict_send_failed() {
  # Given: #42's PR 43 conflicts at aaa111 and its thread t42 finished; T3 refuses the send
  fs_conflict_run; echo "thread t42 is gone" > "$T/t3-send.fail"
  # When
  fs_go watch acme/app --once
  # Then
  eq card '{"mark":"you","action":"/ready-pr send failed: thread t42 is gone"}' "$(fs_board '.issues[0] | {mark, action}')"
  eq wake '["you #42"]' "$(jq -c .wake <<<"$out")"
}

t_fs_conflict_failed_once() {
  # Given: a watcher check whose /ready-pr send failed; T3 takes sends again
  fs_conflict_run; echo "thread t42 is gone" > "$T/t3-send.fail"
  fs_go watch acme/app --once
  rm "$T/t3-send.fail"
  # When
  fs_go watch acme/app --once
  # Then
  lacks sends "\$ready-pr" "$(fs_sends)"
}

t_fs_conflict_new_head() {
  # Given: the conflict at aaa111 sent, then PR 43 conflicts again at bbb222
  fs_conflict_run; fs_go watch acme/app --once
  fs_conflict 42 43 CONFLICTING bbb222
  # When
  fs_go watch acme/app --once
  # Then
  eq line '[{"ref":"acme/app#42","pr":43,"thread":"t42"}]' "$(jq -c .sent <<<"$out")"
  eq state '["aaa111","bbb222"]' "$(fs_state '[.conflicts[] | .head]')"
}

t_fs_conflict_none() {
  # Given: PR 43 is MERGEABLE, PR 45 is UNKNOWN, and both threads are completed
  fs_setup; fs_conflict 42 43 MERGEABLE aaa111; fs_conflict 44 45 UNKNOWN ccc333; fs_start 42 44; fs_at 2026-10-28T12:00:00Z
  fs_record 42 ticket t42 ship; fs_record 44 ticket t44 ship
  echo '[{"threadId":"t42","status":"completed"},{"threadId":"t44","status":"completed"}]' > "$T/t3-threads.json"
  # When
  fs_go watch acme/app --once
  # Then
  eq line '[]' "$(jq -c .sent <<<"$out")"
  eq sends none "$(fs_sends)"
}

t_fs_conflict_shared_pr() {
  # Given: PR 43 conflicts and closes both #42 and #44; threads t42 and t44 are completed
  local pr='{"number":43,"url":"https://github.com/acme/app/pull/43","state":"OPEN","createdAt":"2026-10-28T13:00:00Z","body":"","mergeable":"CONFLICTING","headRefOid":"aaa111"}'
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]' '[]' "[$pr]"; fs_issue 44 OPEN '["size/S","difficulty/easy"]' '[]' "[$pr]"; fs_start 42 44; fs_at 2026-10-28T12:00:00Z
  fs_record 42 ticket t42 ship; fs_record 44 ticket t44 ship
  echo '[{"threadId":"t42","status":"completed"},{"threadId":"t44","status":"completed"}]' > "$T/t3-threads.json"
  # When
  fs_go watch acme/app --once
  # Then
  eq line '[{"ref":"acme/app#42","pr":43}]' "$(jq -c '[.sent[] | {ref, pr}]' <<<"$out")"
  eq sends "thread send t42 \$ready-pr --here https://github.com/acme/app/pull/43" "$(fs_sends)"
}

t_fs_conflict_shared_owner() {
  # Given: PR 43 conflicts and closes #42 and #44; #42's thread t42 runs, #44's thread t44 is completed
  local pr='{"number":43,"url":"https://github.com/acme/app/pull/43","state":"OPEN","createdAt":"2026-10-28T13:00:00Z","body":"","mergeable":"CONFLICTING","headRefOid":"bbb222"}'
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]' '[]' "[$pr]"; fs_issue 44 OPEN '["size/S","difficulty/easy"]' '[]' "[$pr]"; fs_start 42 44; fs_at 2026-10-28T12:00:00Z
  fs_record 42 ticket t42 ship; fs_record 44 ticket t44 ship
  echo '[{"threadId":"t42","status":"running"},{"threadId":"t44","status":"completed"}]' > "$T/t3-threads.json"
  # When
  fs_go watch acme/app --once
  # Then
  eq line '[]' "$(jq -c .sent <<<"$out")"
}

t_fs_conflict_one_per_thread() {
  # Given: #42 has PRs 43 and 45, both conflicting, and thread t42 is completed
  local a='{"number":43,"url":"https://github.com/acme/app/pull/43","state":"OPEN","createdAt":"2026-10-28T13:00:00Z","body":"","mergeable":"CONFLICTING","headRefOid":"aaa111"}'
  local b='{"number":45,"url":"https://github.com/acme/app/pull/45","state":"OPEN","createdAt":"2026-10-28T13:00:00Z","body":"","mergeable":"CONFLICTING","headRefOid":"ccc333"}'
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]' '[]' "[$a,$b]"; fs_start 42; fs_at 2026-10-28T12:00:00Z; fs_record 42 ticket t42 ship
  echo '[{"threadId":"t42","status":"completed"}]' > "$T/t3-threads.json"
  # When
  fs_go watch acme/app --once
  # Then
  eq line '[43]' "$(jq -c '[.sent[] | .pr]' <<<"$out")"
}

t_fs_check_no_conflict() {
  # Given: #42's PR 43 conflicts at aaa111, and thread t42 is completed
  fs_conflict_run
  # When
  fs_go check acme/app
  # Then
  eq line false "$(jq -c 'has("conflicts")' <<<"$out")"
  eq state null "$(fs_state .conflicts)"
  eq sends none "$(fs_sends)"
}

t_fs_task_starts_complete_task() {
  # Given: a run of #42, open, labelled manual
  fs_setup; fs_issue 42 OPEN '["manual"]'; fs_start 42
  # When
  fs_go check acme/app
  # Then
  has stdout '"command":"complete-task"' "$out"
  has stdout '"model":"claude-opus-5-5"' "$out"
  has stdout '"effort":"high"' "$out"
  has stdout '"message":"$complete-task --ready --here #42"' "$out"
  has stdout '"thread_title":"#42 Export orders"' "$out"
  lacks stdout '"runtime_mode"' "$out"
}

t_fs_second_task_waits() {
  # Given: a run of #42 and #43, both open and manual
  fs_setup; fs_issue 42 OPEN '["manual"]'; fs_issue 43 OPEN '["manual"]'; fs_start 42 43
  # When
  fs_go check acme/app
  # Then
  eq starts '["acme/app#42"]' "$(jq -c '[.starts[] | .ref]' <<<"$out")"
  has stdout '"wait":"waits for the task turn: acme/app#42"' "$out"
  eq state '["acme/app#42"]' "$(fs_state '.task_turn')"
}

# fs_other_run <status> [watcher-pid]: a run of acme/web whose state holds the
# task turn for #7, with its watcher's pid. The status `broken` writes a state
# file that does not parse, and `old` a running run saved before refs.
fs_other_run() {
  local f="$T/orchestrate/acme-web/20260101T000000Z/state.json"
  mkdir -p "$(dirname "$f")"
  case "$1" in
    broken) echo '{"repo":' > "$f"; return ;;
    old) echo '{"repo": "acme/web", "status": "running", "set": [7], "threads": [{"number": 7, "status": "started"}]}' > "$f"; return ;;
  esac
  jq -cn --arg s "$1" --arg p "${2:-}" '{repo: "acme/web", status: $s, task_turn: ["acme/web#7"],
    timer: {watcher: (if $p == "" then null else {pid: ($p | tonumber)} end)}}' > "$f"
}

t_fs_other_run_holds_turn() {
  # Given: a run of #42, open and manual; a running run of acme/web, whose
  # watcher is alive, holds the turn for #7
  local w
  fs_setup; fs_issue 42 OPEN '["manual"]'; fs_start 42
  (exec -a "orchestrate.sh watch acme/web --loop" /bin/sleep 60) & w=$!
  fs_other_run running "$w"
  # When
  fs_go check acme/app
  kill "$w"
  # Then
  has stdout '"starts":[]' "$out"
  has stdout '"wait":"waits for the task turn: acme/web#7"' "$out"
}

t_fs_dead_watcher_no_turn() {
  # Given: a run of #42, open and manual; a running run of acme/web holds the
  # turn for #7, but its watcher's pid now runs something else, as after a restart
  fs_setup; fs_issue 42 OPEN '["manual"]'; fs_start 42; fs_other_run running "$$"
  # When
  fs_go check acme/app
  # Then
  has stdout '"message":"$complete-task --ready --here #42"' "$out"
}

t_fs_broken_run_stops() {
  # Given: a run of #42, open and manual; another run's state file does not parse
  fs_setup; fs_issue 42 OPEN '["manual"]'; fs_start 42; fs_other_run broken
  # When
  fs_go check acme/app
  # Then
  eq exit 1 "$code"
  lacks stdout '/complete-task' "$out"
}

t_fs_old_other_run_skipped() {
  # Given: a run of #42, open and manual; another run was saved before refs
  fs_setup; fs_issue 42 OPEN '["manual"]'; fs_start 42; fs_other_run old
  # When
  fs_go check acme/app
  # Then
  eq result '0 ["acme/app#42"]' "$code $(jq -c '[.starts[] | .ref]' <<<"$out")"
}

t_fs_failed_task_launch_frees_turn() {
  # Given: a run of #42, manual, claimed by a check, so it holds the turn
  fs_setup; fs_issue 42 OPEN '["manual"]'; fs_start 42
  fs_go check acme/app
  eq "turn held" '["acme/app#42"]' "$(fs_state '.task_turn')"
  # When
  fs_go started acme/app 42 task --failed "no reply"
  # Then
  eq exit 0 "$code"
  eq state '[]' "$(fs_state '.task_turn')"
}

t_fs_closed_task_frees_turn() {
  # Given: a run of #42 and #43, both manual; #42's task thread started, then #42 closed
  fs_setup; fs_issue 42 OPEN '["manual"]'; fs_issue 43 OPEN '["manual"]'; fs_start 42 43
  fs_record 42 task t42
  fs_issue 42 CLOSED '["manual"]'; fs_issue 43 OPEN '["manual"]'
  # When
  fs_go check acme/app
  # Then
  has stdout '"message":"$complete-task --ready --here #43"' "$out"
}

t_fs_unlabeled_waits() {
  # Given: a run of #42, open, labelled only p1
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_start 42
  # When
  fs_go check acme/app
  # Then
  has stdout '"starts":[]' "$out"
  has stdout '"stage":"unlabeled"' "$out"
}

t_fs_closed_seed_done() {
  # Given: a run of #42 and #43; #42 is closed and still labelled seed
  fs_setup; fs_issue 42 CLOSED '["seed"]'; fs_issue 43 OPEN '["p1"]'; fs_start 42 43
  # When
  fs_go check acme/app
  # Then
  has stdout '"starts":[]' "$out"
  has stdout '"label":"#42","url":"https://github.com/acme/app/issues/42","title":"Export orders","stage":"done"' "$out"
}

t_fs_open_blocker_holds() {
  # Given: a run of #42, size/S, blocked by open #41 and closed #40
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]' '[{"number":41,"state":"OPEN"},{"number":40,"state":"CLOSED"}]'; fs_start 42
  # When
  fs_go check acme/app
  # Then
  has stdout '"starts":[]' "$out"
  has stdout '"free":false,"blocked_by":["acme/app#41"]' "$out"
}

t_fs_closed_blockers_free() {
  # Given: a run of #42, size/S, blocked by closed #41
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]' '[{"number":41,"state":"CLOSED"}]'; fs_start 42
  # When
  fs_go check acme/app
  # Then
  has stdout '"free":true,"blocked_by":[]' "$out"
  has stdout '"message":"$ship --here #42"' "$out"
}

t_fs_restart_fresh_thread() {
  # Given: #42's ticket thread t42 started; #42 is still size/S
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42; fs_record 42 ticket t42
  # When
  fs_go change acme/app restart 42
  eq "restart exit" 0 "$code"
  fs_go check acme/app
  # Then
  has stdout '"ref":"acme/app#42","stage":"ticket"' "$out"
  eq threads '[{"ref":"acme/app#42","status":"pending"}]' "$(fs_state '[.threads[] | {ref, status}]')"
}

t_fs_failed_launch_not_again() {
  # Given: #42 was claimed, and its launch failed with "no reply"
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42
  fs_go check acme/app
  fs_go started acme/app 42 ticket --failed "no reply"
  eq "started exit" 0 "$code"
  # When
  fs_go check acme/app
  # Then
  has stdout '"starts":[]' "$out"
  has stdout '"thread":null,"thread_status":null,"claim":"failed","why":"no reply"' "$out"
  has stdout '"wake":true' "$out"
}

t_fs_epic_brings_subs() {
  # Given: a run of epic #70 with open #71 (size/S) and closed #72
  fs_setup; fs_issue 70 OPEN '[]' '[]' '[]' '[{"number":71,"state":"OPEN"},{"number":72,"state":"CLOSED"}]' "Order export"
  fs_issue 71 OPEN '["size/S","difficulty/easy"]'; fs_start 70
  # When
  fs_go check acme/app
  # Then
  has stdout '"joined":["acme/app#71"]' "$out"
  has stdout '"label":"#70","url":"https://github.com/acme/app/issues/70","title":"Order export","stage":"epic"' "$out"
  has stdout '"ref":"acme/app#71","stage":"ticket"' "$out"
  eq set '["acme/app#70","acme/app#71"]' "$(fs_state .set)"
}

t_fs_cut_answer() {
  # Given: a run of unlabeled #42 "Rewrite the order store", label p1, proposed cut, answered yes
  fs_setup; fs_issue 42 OPEN '["p1"]' '[]' '[]' '[]' "Rewrite the order store"; fs_start 42
  fs_go proposed acme/app 42 cut; fs_go change acme/app answer 42 yes
  # When
  fs_go check acme/app
  # Then
  has stdout '"starts":[]' "$out"
  eq card '{"column":"shape","mark":"you","action":"Cut it with /file-epic"}' "$(fs_board '.issues[0] | {column, mark, action}')"
}

t_fs_followup_joins() {
  # Given: a run of #42, since closed by merged PR 43, whose Follow-ups name #50, an open seed
  local pr='{"number":43,"url":"https://github.com/acme/app/pull/43","state":"MERGED","createdAt":"2026-10-28T13:00:00Z","body":"## Summary\n\nx\n\n## Follow-ups\n\n#50: retry the export\n"}'
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42
  fs_issue 42 CLOSED '["size/S","difficulty/easy"]' '[]' "[$pr]"; fs_issue 50 OPEN '["seed"]' '[]' '[]' '[]' "Retry the export"
  # When
  fs_go check acme/app
  # Then
  has stdout '"joined":["acme/app#50"]' "$out"
  has stdout '"message":"$grill --here #50"' "$out"
}

# fs_lib: a checkout of acme/lib at $T/dev/lib.
fs_lib() {
  git init -q -b main "$T/dev/lib"
  git -C "$T/dev/lib" -c user.email=t@example.invalid -c user.name=t commit -q --allow-empty -m init
  git -C "$T/dev/lib" remote add origin https://github.com/acme/lib.git
}

# fs_lib_epic: a run of epic acme/app#70 whose open sub-issue acme/lib#5 is
# an S ticket, with a checkout of acme/lib.
fs_lib_epic() {
  fs_setup; fs_lib
  fs_issue 70 OPEN '[]' '[]' '[]' '[{"number":5,"state":"OPEN","repository":{"nameWithOwner":"acme/lib"}}]' "Order export"
  FS_REPO=lib fs_issue 5 OPEN '["size/S","difficulty/easy"]' '[]' '[]' '[]' "Shared parser"
  fs_start 70
}

t_fs_other_repo_part_starts() {
  # Given: epic acme/app#70, whose open sub-issue acme/lib#5 is an S ticket
  fs_lib_epic
  # When
  fs_go check acme/app
  # Then
  eq ref acme/lib#5 "$(jq -r '.starts[0].ref' <<<"$out")"
  eq path "$T/dev/lib" "$(jq -r '.starts[0].path' <<<"$out")"
  eq board '{"label":"lib#5","url":"https://github.com/acme/lib/issues/5"}' \
    "$(fs_board '.issues[] | select(.ref == "acme/lib#5") | {label, url}')"
}

t_fs_other_repo_adds_project() {
  # Given: epic acme/app#70, whose part acme/lib#5 is an S ticket, in a folder that is no T3 project yet
  fs_lib_epic; echo "$T/dev/lib" > "$T/no-project"
  # When
  fs_go check acme/app
  # Then
  has log "project add $T/dev/lib" "$(cat "$T/t3.log")"
  eq ref acme/lib#5 "$(jq -r '.starts[0].ref' <<<"$out")"
}

t_fs_no_checkout_asks() {
  # Given: epic acme/app#70, whose open sub-issue acme/lib#5 has no checkout on this machine
  fs_setup
  fs_issue 70 OPEN '[]' '[]' '[]' '[{"number":5,"state":"OPEN","repository":{"nameWithOwner":"acme/lib"}}]' "Order export"
  FS_REPO=lib fs_issue 5 OPEN '["size/S","difficulty/easy"]' '[]' '[]' '[]' "Shared parser"
  fs_start 70
  # When
  fs_go check acme/app
  # Then
  eq row '{"ask":true,"wait":false}' "$(jq -c '.issues[] | select(.ref == "acme/lib#5") | {ask: has("ask"), wait: has("wait")}' <<<"$out")"
}

# fs_lib_run [thread] [started_at]: a live run of acme/lib#5 that started
# 2026-11-01, or at the given time, with a started thread for #5 when the
# thread is not "".
fs_lib_run() {
  local f
  fs_in f2 start acme/lib --skill ship-set --name "#5" --env e1 5; eq "lib start exit" 0 "$code"
  f="$(ls -1d "$T"/orchestrate/acme-lib/*/ | sort | tail -1)state.json"
  jq -c --arg t "${1:-}" --arg at "${2:-2026-11-01T00:00:00Z}" '.started_at = $at
    | if $t == "" then . else .threads += [{ref: "acme/lib#5", stage: "ticket", thread: $t, status: "started", command: "ship"}] end' \
    "$f" > "$f.new" && mv "$f.new" "$f"
}

t_fs_owned_by_other_run() {
  # Given: a live acme/lib run with a thread for acme/lib#5, and a later acme/app run whose epic holds it
  fs_lib_epic; fs_lib_run t5
  # When
  fs_go check acme/app
  # Then
  eq starts '[]' "$(jq -c .starts <<<"$out")"
  has wait 'owned by [🧭 #5](t3-thread://v1/f2)' "$(jq -r '.issues[] | select(.ref == "acme/lib#5") | .wait' <<<"$out")"
}

t_fs_two_runs_one_start() {
  # Given: a live acme/lib run holding acme/lib#5 with no thread, and a later acme/app run whose epic holds it
  fs_lib_epic; fs_lib_run
  # When
  fs_go check acme/app; local app="$out"
  fs_in f2 check acme/lib
  # Then
  eq "app starts" '[]' "$(jq -c .starts <<<"$app")"
  eq "lib starts" '["acme/lib#5"]' "$(jq -c '[.starts[].ref]' <<<"$out")"
}

t_fs_second_start_second_run() {
  # Given: #42 and #43, open, size/S; a running run of #42 led by f1, its
  # folder renamed so the second start has its own second
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_issue 43 OPEN '["size/S","difficulty/easy"]'; fs_start 42
  mv "$(fs_run)" "$T/orchestrate/acme-app/20200101T000000Z"
  # When
  fs_in f2 start acme/app --skill ship-set --name "#43" --env e1 43
  # Then
  eq runs 2 "$(ls -1 "$T/orchestrate/acme-app" | wc -l | tr -d ' ')"
}

t_fs_one_repo_first_run_owns() {
  # Given: #42, open, size/S; run A of #42 led by f1, checked once, so it
  # claimed #42's ship thread, its folder renamed; then run B of #42 in f2
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42; fs_go check acme/app
  mv "$(fs_run)" "$T/orchestrate/acme-app/20200101T000000Z"
  fs_in f2 start acme/app --skill ship-set --name "#42" --env e1 42
  # When: B, the newest run, checks
  fs_in f2 check acme/app
  # Then
  eq row '{"starts":[],"mark":"blocked","action":"waits: owned by [🧭 #42](t3-thread://v1/f1)"}' \
    "$(jq -c '{starts, mark: .issues[0].mark, action: .issues[0].action}' <<<"$out")"
}

t_fs_same_second_runs_one_owner() {
  # Given: a paused acme/app run whose epic holds acme/lib#5, after a check; an
  # acme/lib run of #5, started the same second, with no thread for it
  fs_lib_epic; fs_go timer acme/app pause; fs_go check acme/app
  fs_lib_run "" "$(fs_state -r .started_at)"
  # When
  fs_in f2 check acme/lib
  # Then: acme/app sorts first, so the lib run waits on it
  eq starts '[]' "$(jq -c .starts <<<"$out")"
  has wait 'owned by [🧭 #70]' "$(jq -r '.issues[] | select(.ref == "acme/lib#5") | .wait' <<<"$out")"
}

t_fs_check_waits_for_claims_lock() {
  # Given: the run of epic acme/app#70 with part acme/lib#5; another run's check holds the claims lock
  local holder done=""
  fs_lib_epic
  # The check must really wait, so the fake no-op sleep goes.
  rm "$T/bin/sleep"
  /bin/sleep 30 & holder=$!
  mkdir "$T/orchestrate/.claims.lock"; echo "$holder" > "$T/orchestrate/.claims.lock/pid"
  # When
  ( fs_go check acme/app; echo "$code" > "$T/check.code"; printf '%s' "$out" > "$T/check.out" ) &
  # A check alone takes about a second here; it must still wait at 3.
  /bin/sleep 3
  [ -e "$T/check.code" ] || done=no
  rm -rf "$T/orchestrate/.claims.lock"; kill "$holder"
  wait
  # Then
  eq "waited" no "$done"
  eq exit 0 "$(cat "$T/check.code")"
  eq starts '["acme/lib#5"]' "$(jq -c '[.starts[].ref]' "$T/check.out")"
}

t_fs_ref_any_case() {
  # Given: the run of epic acme/app#70, whose part acme/lib#5 joined by GitHub's spelling
  fs_lib_epic; fs_go check acme/app
  # When
  fs_go change acme/app remove Acme/Lib#5
  # Then
  eq exit 0 "$code"
  eq set '["acme/app#70"]' "$(fs_state .set)"
  eq removed '["acme/lib#5"]' "$(fs_state .removed)"
}

t_fs_add_to_set() {
  # Given: a run of #42
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42
  # When
  fs_go change acme/app add 43
  # Then
  eq exit 0 "$code"
  eq set '["acme/app#42","acme/app#43"]' "$(fs_state .set)"
}

t_fs_removed_never_rejoins() {
  # Given: a run of epic #70 with #71 joined, then removed
  fs_setup; fs_issue 70 OPEN '[]' '[]' '[]' '[{"number":71,"state":"OPEN"}]' "Order export"
  fs_issue 71 OPEN '["size/S","difficulty/easy"]'; fs_start 70
  fs_go check acme/app
  fs_go change acme/app remove 71
  eq "remove exit" 0 "$code"
  # When
  fs_go check acme/app
  # Then
  has stdout '"joined":[]' "$out"
  eq sets '{"set":["acme/app#70"],"removed":["acme/app#71"]}' "$(fs_state '{set, removed}')"
}

t_fs_ship_merge_one() {
  # Given: a run of #42, size/S, set to ship merge
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42
  fs_go change acme/app ship merge 42
  eq "ship exit" 0 "$code"
  # When
  fs_go check acme/app
  # Then
  has stdout '"command":"ship","mode":"merge"' "$out"
  has stdout '"message":"$ship --merge --here #42"' "$out"
}

t_fs_ship_merge_all() {
  # Given: a run of #42 and #43; #42's ticket thread t42 started with no mode
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_issue 43 OPEN '["size/S","difficulty/easy"]'; fs_start 42 43; fs_record 42 ticket t42
  # When
  fs_go change acme/app ship merge all
  # Then
  eq exit 0 "$code"
  eq ship '{"acme/app#42":"","default":"merge"}' "$(fs_state .ship)"
}

t_fs_gh_fail_starts_nothing() {
  # Given: a run of #42, size/S; gh is logged out
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42
  printf 'HTTP 401: Bad credentials\n' > "$FAKE_GH/graphql.fail"
  # When
  fs_go check acme/app
  # Then
  eq exit 1 "$code"
  eq stderr "stop: check failed: HTTP 401: Bad credentials" "$err"
  eq state '{"threads":[],"fails":1}' "$(fs_state '{threads, fails: .timer.fails}')"
}

t_fs_t3_fail_starts_nothing() {
  # Given: a run of #42, size/S; T3 does not answer
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42
  printf 'connect ECONNREFUSED\n' > "$T/t3.fail"
  # When
  fs_go check acme/app
  # Then
  eq exit 1 "$code"
  eq stderr "stop: check failed: connect ECONNREFUSED" "$err"
  eq threads '[]' "$(fs_state .threads)"
}

t_fs_check_writes_nothing() {
  # Given: a run of #42 (size/S) and #43 (with an open PR from before the run)
  local pr='{"number":44,"url":"https://github.com/acme/app/pull/44","state":"OPEN","createdAt":"2026-10-27T09:00:00Z","body":""}'
  fs_setup; fs_issue 43 OPEN '["size/S","difficulty/easy"]' '[]' "[$pr]"; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_prs "$pr"; fs_start 42 43
  fs_at 2026-10-28T12:00:00Z
  # When
  fs_go check acme/app
  # Then
  eq exit 0 "$code"
  eq writes "" "$(cat "$FAKE_GH"/*.args | grep -vE '^(api graphql|pr view|repo view|api repos/[^ ]*/issues\?state=open)' || true)"
}

t_fs_two_prs_waits() {
  # Given: #42 has two open PRs from before the run
  fs_two_prs 2026-10-27T10:00:00Z
  # When
  fs_go check acme/app
  # Then
  eq exit 0 "$code"
  has stdout '"starts":[]' "$out"
  has stdout '"wait":"#42 has 2 open PRs: https://github.com/acme/app/pull/43 https://github.com/acme/app/pull/44"' "$out"
}

t_fs_new_pr_keeps_two_prs_wait() {
  # Given: #42 has an open PR from before the run and one from after it
  fs_two_prs 2026-10-28T13:00:00Z
  # When
  fs_go check acme/app
  # Then
  eq exit 0 "$code"
  has stdout '"starts":[]' "$out"
  has stdout '"wait":"#42 has 2 open PRs: https://github.com/acme/app/pull/43 https://github.com/acme/app/pull/44"' "$out"
}

t_fs_sizeless_ship_answer_proposes() {
  # Given: unlabeled #42 answered ship with no size, as a run before sizes were needed saved it
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_start 42
  local st; st="$(fs_run)/state.json"
  jq '.proposals["acme/app#42"] = {route: null, answer: "ship"}' "$st" > "$st.new" && mv "$st.new" "$st"
  # When
  fs_go check acme/app
  # Then
  eq exit 0 "$code"
  has stdout '"propose":["acme/app#42"]' "$out"
}

t_fs_xxl_proposal_proposed_again() {
  # Given: unlabeled #42 proposed and answered xxl, as a run saved it before cut replaced that route
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_start 42
  local st; st="$(fs_run)/state.json"
  jq '.proposals["acme/app#42"] = {route: "xxl", answer: "xxl"}' "$st" > "$st.new" && mv "$st.new" "$st"
  # When
  fs_go check acme/app
  # Then
  eq exit 0 "$code"
  has stdout '"propose":["acme/app#42"]' "$out"
  lacks state '"xxl"' "$(cat "$st")"
}

t_fs_all_closed_done() {
  # Given: a run of #42, which went from bug (t1) to ticket (t2) and is now closed by merged PR 43
  local pr='{"number":43,"url":"https://github.com/acme/app/pull/43","state":"MERGED","createdAt":"2026-10-28T13:00:00Z","body":""}'
  fs_setup; fs_issue 42 OPEN '["bug"]'; fs_start 42; fs_record 42 bug t1; fs_record 42 ticket t2
  fs_issue 42 CLOSED '["size/S","difficulty/easy"]' '[]' "[$pr]"
  # When
  fs_go check acme/app
  # Then
  has stdout '"done":true' "$out"
  has stdout '"number":42,"title":"Export orders","stages":["bug","ticket"]' "$out"
  has stdout '"url":"https://github.com/acme/app/pull/43","state":"MERGED"' "$out"
  has stdout "\"paths\":[\"$T/dev/app\"]" "$out"
  eq status done "$(fs_state -r .status)"
}

t_fs_sync_fast_forwards() {
  # Given: a run of #42; origin's main is one commit ahead of the checked-out main
  fs_origin_ahead
  local was; was="$(fs_short "$T/dev/app" main)"
  # When
  fs_go sync acme/app
  # Then
  fs_fast_forwarded "$was"
  eq main "$(git -C "$T/other" rev-parse main)" "$(git -C "$T/dev/app" rev-parse main)"
}

t_fs_sync_each_repo() {
  # Given: a run with threads in acme/app and acme/lib; each origin's main is one commit ahead
  fs_setup; fs_lib; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42; fs_remote
  git clone -q --bare "$T/dev/lib" "$T/remote-lib.git"
  git -C "$T/dev/lib" config url."$T/remote-lib.git".insteadOf https://github.com/acme/lib.git
  git -C "$T/dev/lib" fetch -q origin
  git clone -q "$T/remote-lib.git" "$T/other-lib"
  fs_set_state --arg app "$T/dev/app" --arg lib "$T/dev/lib" '.threads += [
    {ref: "acme/app#42", repo: "acme/app", path: $app, stage: "ticket", thread: "t1", status: "started"},
    {ref: "acme/lib#5", repo: "acme/lib", path: $lib, stage: "ticket", thread: "t2", status: "started"}]'
  local was_app was_lib
  was_app="$(fs_short "$T/dev/app" main)"; was_lib="$(fs_short "$T/dev/lib" main)"
  fs_push a.txt one
  printf 'two\n' > "$T/other-lib/b.txt"; git -C "$T/other-lib" add b.txt
  git -C "$T/other-lib" -c user.email=t@example.invalid -c user.name=t commit -q -m two
  git -C "$T/other-lib" push -q origin main
  # When
  fs_go sync acme/app
  # Then
  eq exit 0 "$code"
  eq stdout "app: main fast-forwarded $was_app..$(fs_short "$T/other" main)
lib: main fast-forwarded $was_lib..$(fs_short "$T/other-lib" main)" "$out"
}

t_fs_sync_own_commits() {
  # Given: a run of #42; origin's main has a.txt, and the local main has its own commit mine
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42; fs_remote
  fs_push a.txt one
  git -C "$T/dev/app" -c user.email=t@example.invalid -c user.name=t commit -q --allow-empty -m mine
  local mine; mine="$(git -C "$T/dev/app" rev-parse main)"
  # When
  fs_go sync acme/app
  # Then
  eq exit 0 "$code"
  eq stdout "app: main not updated: it has commits origin/main lacks" "$out"
  eq main "$mine" "$(git -C "$T/dev/app" rev-parse main)"
}

t_fs_sync_edits_in_the_way() {
  # Given: a run of #42 synced to origin's a.txt "one"; origin then writes "two",
  # and the checkout has an edit "mine" to a.txt, not committed
  fs_edit_in_the_way
  local one; one="$(git -C "$T/dev/app" rev-parse main)"
  # When
  fs_go sync acme/app
  # Then
  eq exit 0 "$code"
  eq stdout "app: main not updated: error: Your local changes to the following files would be overwritten by merge:" "$out"
  eq edit mine "$(cat "$T/dev/app/a.txt")"
  eq main "$one" "$(git -C "$T/dev/app" rev-parse main)"
}

t_fs_sync_edits_in_the_way_autostash() {
  # Given: as in the edits-in-the-way case, with merge.autoStash on in the checkout
  fs_edit_in_the_way
  local one; one="$(git -C "$T/dev/app" rev-parse main)"
  git -C "$T/dev/app" config merge.autoStash true
  # When
  fs_go sync acme/app
  # Then
  eq exit 0 "$code"
  eq stdout "app: main not updated: error: Your local changes to the following files would be overwritten by merge:" "$out"
  eq main "$one" "$(git -C "$T/dev/app" rev-parse main)"
}

t_fs_sync_ignored_file_in_the_way() {
  # Given: a run of #42; the checkout ignores b.txt and holds its own b.txt,
  # and origin's main starts tracking a b.txt
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42; fs_remote
  echo b.txt >> "$T/dev/app/.git/info/exclude"
  printf 'mine\n' > "$T/dev/app/b.txt"
  local was; was="$(git -C "$T/dev/app" rev-parse main)"
  fs_push b.txt theirs
  # When
  fs_go sync acme/app
  # Then
  eq exit 0 "$code"
  has stdout "app: main not updated: " "$out"
  eq file mine "$(cat "$T/dev/app/b.txt")"
  eq main "$was" "$(git -C "$T/dev/app" rev-parse main)"
}

t_fs_sync_narrow_fetch_refspec() {
  # Given: a run of #42; the checkout's fetch refspec names only another
  # branch, and origin's main is one commit ahead
  fs_origin_ahead
  git -C "$T/dev/app" config remote.origin.fetch '+refs/heads/release:refs/remotes/origin/release'
  local was; was="$(fs_short "$T/dev/app" main)"
  # When
  fs_go sync acme/app
  # Then
  fs_fast_forwarded "$was"
}

t_fs_sync_other_branch() {
  # Given: a run of #42; the checkout is on feat/x, and origin's main is one commit ahead
  fs_origin_ahead
  git -C "$T/dev/app" switch -q -c feat/x
  local was; was="$(fs_short "$T/dev/app" main)"
  # When
  fs_go sync acme/app
  # Then
  fs_fast_forwarded "$was"
  eq branch feat/x "$(git -C "$T/dev/app" branch --show-current)"
  eq main "$(git -C "$T/other" rev-parse main)" "$(git -C "$T/dev/app" rev-parse main)"
}

# fs_done_epic: a done run of epic #70 "Order export", open, whose sub-issues
# #71 and #72 are closed, after the check that ended it.
fs_done_epic() {
  fs_setup; fs_issue 70 OPEN '[]' '[]' '[]' '[{"number":71,"state":"CLOSED"},{"number":72,"state":"CLOSED"}]' "Order export"
  fs_issue 71 CLOSED '["size/S","difficulty/easy"]'; fs_issue 72 CLOSED '["size/S","difficulty/easy"]'; fs_start 70 71 72
  fs_go check acme/app
}

t_fs_close_epics_closes_done_epic() {
  # Given: a done run of epic #70, open, whose sub-issues #71 and #72 are closed
  fs_done_epic; printf '' > "$FAKE_GH/issue-close.json"
  # When
  fs_go close-epics acme/app
  # Then
  eq exit 0 "$code"
  eq stdout "#70 closed" "$out"
  eq "close args" "issue close 70 --repo acme/app --reason completed" "$(cat "$FAKE_GH/issue-close.args")"
}

t_fs_close_epics_not_done() {
  # Given: a running run of epic #70, open, whose sub-issue #71 is open, after a check
  fs_setup; fs_issue 70 OPEN '[]' '[]' '[]' '[{"number":71,"state":"OPEN"}]' "Order export"
  fs_issue 71 OPEN '["size/S","difficulty/easy"]'; fs_start 70 71
  fs_go check acme/app; printf '' > "$FAKE_GH/issue-close.json"
  # When
  fs_go close-epics acme/app
  # Then
  eq exit 1 "$code"
  eq stderr "stop: the run in acme/app is not done; close-epics runs only at its end" "$err"
  eq "close calls" no "$([ -e "$FAKE_GH/issue-close.calls" ] && echo yes || echo no)"
}

t_fs_close_epics_sub_reopened() {
  # Given: a done run of epic #70; its sub-issue #71 opened again after the last check
  fs_done_epic; printf '' > "$FAKE_GH/issue-close.json"
  fs_issue 70 OPEN '[]' '[]' '[]' '[{"number":71,"state":"OPEN"},{"number":72,"state":"CLOSED"}]' "Order export"
  # When
  fs_go close-epics acme/app
  # Then
  eq exit 0 "$code"
  eq stdout "#70 not closed: #71 is still open" "$out"
  eq "close calls" no "$([ -e "$FAKE_GH/issue-close.calls" ] && echo yes || echo no)"
}

# fs_nested_epic: a run of epic #70 "Order export", whose open sub-issue is
# epic #71 "Inner", whose one sub-issue #72 is closed.
fs_nested_epic() {
  fs_setup; fs_issue 70 OPEN '[]' '[]' '[]' '[{"number":71,"state":"OPEN"}]' "Order export"
  fs_issue 71 OPEN '[]' '[]' '[]' '[{"number":72,"state":"CLOSED"}]' "Inner"
  fs_issue 72 CLOSED '["size/S","difficulty/easy"]'; fs_start 70
}

t_fs_nested_epic_done() {
  # Given: epic #70 over epic #71 over closed #72
  fs_nested_epic
  # When
  fs_go check acme/app
  # Then
  has stdout '"done":true' "$out"
}

t_fs_close_epics_inner_first() {
  # Given: the done run of epic #70 over epic #71 over closed #72; the
  # second read of the close shows #71 closed, as GitHub would after its close
  local n
  fs_nested_epic; fs_go check acme/app; printf '' > "$FAKE_GH/issue-close.json"
  n="$(cat "$FAKE_GH/graphql.calls")"
  cp "$FAKE_GH/graphql.json" "$T/graphql.keep"
  fs_issue 70 OPEN '[]' '[]' '[]' '[{"number":71,"state":"CLOSED"}]' "Order export"
  fs_issue 71 CLOSED '[]' '[]' '[]' '[{"number":72,"state":"CLOSED"}]' "Inner"
  mv "$FAKE_GH/graphql.json" "$FAKE_GH/graphql.$((n + 2)).json"; mv "$T/graphql.keep" "$FAKE_GH/graphql.json"
  # When
  fs_go close-epics acme/app
  # Then
  eq exit 0 "$code"
  eq stdout "$(printf '#71 closed\n#70 closed')" "$out"
}

t_fs_epic_done() {
  # Given: a run of epic #70, open, whose sub-issues #71 and #72 are closed
  fs_setup; fs_issue 70 OPEN '[]' '[]' '[]' '[{"number":71,"state":"CLOSED"},{"number":72,"state":"CLOSED"}]' "Order export"
  fs_issue 71 CLOSED '["size/S","difficulty/easy"]'; fs_issue 72 CLOSED '["size/S","difficulty/easy"]'; fs_start 70 71 72
  # When
  fs_go check acme/app
  # Then
  has stdout '"done":true' "$out"
  has stdout '"label":"#70","url":"https://github.com/acme/app/issues/70","title":"Order export","stage":"epic"' "$out"
}

t_fs_paused_starts_nothing() {
  # Given: a run of #42, size/S, paused
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42
  fs_go timer acme/app pause
  eq "pause exit" 0 "$code"
  # When
  fs_go check acme/app
  # Then
  has stdout '"status":"paused","starts":[]' "$out"
  eq threads '[]' "$(fs_state .threads)"
}

# fs_sends: the lines the fake t3 sent, or "none" when it sent nothing.
fs_sends() { if [ -e "$T/t3-sends.log" ]; then cat "$T/t3-sends.log"; else echo none; fi; }

t_fs_watch_quiet() {
  # Given: a run of unlabeled #42, answered skip
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_start 42; fs_go change acme/app answer 42 skip
  # When
  fs_go watch acme/app --once
  # Then
  eq exit 0 "$code"
  eq line '{"wake":[],"woke":false,"sent":[]}' "$out"
  eq sends none "$(fs_sends)"
}

t_fs_watch_syncs() {
  # Given: a run of #42; origin's main is one commit ahead of the checkout's main
  fs_origin_ahead
  # When
  fs_go watch acme/app --once
  # Then
  eq main "$(git -C "$T/other" rev-parse main)" "$(git -C "$T/dev/app" rev-parse main)"
}

t_fs_watch_up_to_date_quiet() {
  # Given: a run of #42; origin's main is the checkout's main
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42; fs_remote
  # When
  fs_go watch acme/app --once
  # Then
  eq stderr "" "$err"
}

t_fs_watch_claims_nothing() {
  # Given: a run of #42, size/S; the orchestrator thread f1 is running
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42
  echo '[{"threadId":"f1","status":"running"}]' > "$T/t3-threads.json"
  # When
  fs_go watch acme/app --once
  # Then
  eq state '{"threads":[],"seen":null,"fails":0,"timed":true}' \
    "$(fs_state '{threads, seen, fails: .timer.fails, timed: (.timer.checked_at != null)}')"
}

# fs_orchestrator <status>: T3 lists the orchestrator thread f1 with that status.
fs_orchestrator() { jq -cn --arg s "$1" '[{threadId: "f1", status: $s}]' > "$T/t3-threads.json"; }

t_fs_watch_wakes_start() {
  # Given: a run of #42, size/S; the orchestrator thread f1 finished its turn
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42; fs_orchestrator completed
  # When
  fs_go watch acme/app --once
  # Then
  eq line '{"wake":["start #42"],"woke":true,"sent":[]}' "$out"
  eq sends "thread send f1 \$ship-set check" "$(fs_sends)"
  eq threads '[]' "$(fs_state .threads)"
}

# fs_failed_launch: a run of #42, rated easy, whose launch failed with "no
# reply"; the orchestrator thread f1 finished its turn.
fs_failed_launch() {
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42
  fs_go check acme/app
  fs_go started acme/app 42 ticket --failed "no reply"
  fs_orchestrator completed
}

t_fs_mark_wakes_once() {
  # Given: a run of #42 whose launch failed; one watch ran
  fs_failed_launch
  fs_go watch acme/app --once
  # When
  fs_go watch acme/app --once
  # Then
  eq line '{"wake":[],"woke":false,"sent":[]} thread send f1 $ship-set check' "$out $(fs_sends)"
}

t_fs_mark_comes_back() {
  # Given: as "a mark wakes once" after its two watches; then a restart, a check, and a second failed launch
  fs_failed_launch
  fs_go watch acme/app --once; fs_go watch acme/app --once
  fs_go change acme/app restart 42; fs_go check acme/app
  fs_go started acme/app 42 ticket --failed "no reply"
  # When
  fs_go watch acme/app --once
  # Then
  eq wake '["you #42"]' "$(jq -c .wake <<<"$out")"
}

t_fs_failed_wake_again() {
  # Given: a run of #42 whose launch failed; one watch ran while T3 refused sends
  fs_failed_launch
  echo "T3 is down" > "$T/t3-send.fail"; fs_go watch acme/app --once; rm "$T/t3-send.fail"
  # When
  fs_go watch acme/app --once
  # Then
  eq line '{"wake":["you #42"],"woke":true,"sent":[]}' "$out"
}

t_fs_watch_running_not_woken() {
  # Given: a run of #42, size/S; the orchestrator thread f1 is running
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42; fs_orchestrator running
  # When
  fs_go watch acme/app --once
  # Then
  eq line '{"wake":["start #42"],"woke":false,"sent":[]}' "$out"
  eq sends none "$(fs_sends)"
}

t_fs_watch_third_fail_wakes() {
  # Given: a run of #42, size/S; gh is logged out, and two watcher checks failed
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42
  printf 'HTTP 401: Bad credentials\n' > "$FAKE_GH/graphql.fail"
  fs_go watch acme/app --once; fs_go watch acme/app --once
  # When
  fs_go watch acme/app --once; fs_go watch acme/app --once
  # Then
  eq sends "thread send f1 \$ship-set check" "$(fs_sends)"
  eq state '{"fails":4,"alerted":true}' "$(fs_state '{fails: .timer.fails, alerted: .timer.alerted}')"
}

t_fs_resume_clears_alert() {
  # Given: a stopped run of #42 after three failed checks that woke the thread
  fs_setup; fs_issue 42 OPEN '["manual"]'; fs_start 42
  fs_set_state '.timer.fails = 3 | .timer.alerted = true'; fs_go timer acme/app stop
  # When
  fs_go resume acme/app --env e1
  # Then
  eq state '{"fails":0,"alerted":false}' "$(fs_state '{fails: .timer.fails, alerted: .timer.alerted}')"
}

# fs_real_wait: the fake sleep waits 30 seconds for a wait of a minute or
# more, as the watcher loop's, and returns at once for a shorter one.
fs_real_wait() {
  printf '#!/usr/bin/env bash\n[ "${1%%%%.*}" -lt 60 ] || exec /bin/sleep 30\n' > "$T/bin/sleep"
  chmod +x "$T/bin/sleep"
}

# fs_gone <pid>: yes once the process has ended, within 3 seconds, else no.
fs_gone() {
  local i
  for i in $(seq 30); do kill -0 "$1" 2>/dev/null || { echo yes; return; }; /bin/sleep 0.1; done
  echo no
}

t_fs_watch_starts() {
  # Given: a run of #42, a manual task; the loop's wait is real
  fs_setup; fs_issue 42 OPEN '["manual"]'; fs_start 42; fs_real_wait
  # When
  fs_go watch acme/app
  # Then
  local pid; pid="$(jq -r .pid <<<"$out")"
  eq exit 0 "$code"
  eq alive yes "$(kill -0 "$pid" 2>/dev/null && echo yes || echo no)"
  eq state "$pid" "$(fs_state .timer.watcher.pid)"
  fs_go timer acme/app stop
}

t_fs_pause_ends_watcher() {
  # Given: a run of #42 with a watcher
  fs_setup; fs_issue 42 OPEN '["manual"]'; fs_start 42; fs_real_wait
  fs_go watch acme/app; local pid; pid="$(jq -r .pid <<<"$out")"
  # When
  fs_go timer acme/app pause
  # Then
  eq gone yes "$(fs_gone "$pid")"
  eq state null "$(fs_state .timer.watcher)"
}

t_fs_stop_ends_watcher() {
  # Given: a run of #42 with a watcher
  fs_setup; fs_issue 42 OPEN '["manual"]'; fs_start 42; fs_real_wait
  fs_go watch acme/app; local pid; pid="$(jq -r .pid <<<"$out")"
  # When
  fs_go timer acme/app stop
  # Then
  eq gone yes "$(fs_gone "$pid")"
  eq state null "$(fs_state .timer.watcher)"
}

t_fs_watch_loop_ends() {
  # Given: a paused run of #42 whose watcher has the token t
  fs_setup; fs_issue 42 OPEN '["manual"]'; fs_start 42; fs_go timer acme/app pause
  fs_set_state '.timer.watcher = {token: "t", pid: null}'
  # When
  fs_go watch acme/app --loop "$(fs_run)" t
  # Then
  eq exit 0 "$code"
  eq stdout "" "$out"
}

t_fs_thread_kept() {
  # Given: a stopped run of #42 from the orchestrator thread f1
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42
  eq before '"f1"' "$(fs_state .thread)"
  fs_go timer acme/app stop
  # When
  fs_in f2 resume acme/app --env e1
  # Then
  eq after '"f2"' "$(fs_state .thread)"
}

t_fs_stop_keeps_state() {
  # Given: a run of #42
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42
  # When
  fs_go timer acme/app stop
  # Then
  eq exit 0 "$code"
  eq status stopped "$(fs_state -r .status)"
}

t_fs_resume_one() {
  # Given: a stopped run of #42
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42
  fs_go timer acme/app stop
  # When
  fs_in f2 resume acme/app --env e1
  # Then
  eq exit 0 "$code"
  has stdout '"name":"#42","every":5}' "$out"
  eq state '{"status":"running","link":"[🧭 #42](t3-thread://v1/f2)"}' "$(fs_state '{status, link}')"
}

t_fs_old_run_refused() {
  # Given: a stopped run of #42, saved before refs
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42
  fs_go timer acme/app stop; fs_set_state '.set = [42]'
  cp "$(fs_run)/state.json" "$T/before.json"
  # When
  fs_in f2 resume acme/app --env e1
  # Then
  eq exit 1 "$code"
  has stderr "$(fs_run)" "$err"
  cmp "$T/before.json" "$(fs_run)/state.json"
}

# fs_two_stopped: run A of #42 led by f1, stopped, its folder
# 20200101T000000Z, and run B of #43 led by f2, stopped, its folder
# 20200102T000000Z.
fs_two_stopped() {
  fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_issue 43 OPEN '["size/S","difficulty/easy"]'
  fs_start 42; fs_go timer acme/app stop; mv "$(fs_run)" "$T/orchestrate/acme-app/20200101T000000Z"
  fs_in f2 start acme/app --skill ship-set --name "#43" --env e1 43; fs_in f2 timer acme/app stop
  mv "$(fs_run)" "$T/orchestrate/acme-app/20200102T000000Z"
}

t_fs_resume_several_stops() {
  # Given: two stopped runs, A led by f1 and B led by f2
  fs_setup; fs_two_stopped
  # When: said in f3, with no run named
  fs_in f3 resume acme/app --env e1
  # Then
  eq result '1 [{"thread":"f1","status":"stopped"},{"thread":"f2","status":"stopped"}]' \
    "$code $(jq -sc 'map({thread, status})' "$T"/orchestrate/acme-app/*/state.json)"
}

t_fs_resume_named() {
  # Given: two stopped runs, A led by f1 and B led by f2
  fs_setup; fs_two_stopped
  # When: said in f3, naming run A
  fs_in f3 resume acme/app --env e1 --run 20200101T000000Z
  # Then
  eq runs '[{"thread":"f3","status":"running"},{"thread":"f2","status":"stopped"}]' \
    "$(jq -sc 'map({thread, status})' "$T"/orchestrate/acme-app/*/state.json)"
}

t_fs_unlabeled_listed() {
  # Given: a run of #42, open, p1 in the store, and seed a label only on GitHub
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_start 42
  jq '.data.repository.i42.labels = {nodes: [{name: "seed"}]}' "$FAKE_GH/graphql.json" > "$T/g.json"
  mv "$T/g.json" "$FAKE_GH/graphql.json"
  # When
  fs_go check acme/app
  # Then
  eq exit 0 "$code"
  has stdout '"proposal":null,"answer":null' "$out"
  has stdout '"propose":["acme/app#42"]' "$out"
  has stdout '"starts":[]' "$out"
}

t_fs_added_unlabeled_listed() {
  # Given: a run of #42 (size/S); #43, open, no label, added
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_issue 43 OPEN '[]'; fs_start 42; fs_go change acme/app add 43
  # When
  fs_go check acme/app
  # Then
  has stdout '"propose":["acme/app#43"]' "$out"
  has stdout '"message":"$ship --here #42"' "$out"
}

t_fs_proposed_prints_row() {
  # Given: a run of unlabeled #42
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_start 42
  # When
  fs_go proposed acme/app 42 ship --size M
  # Then
  eq exit 0 "$code"
  eq stdout '{"ref":"acme/app#42","label":"#42","route":"ship","size":"M","model":"gemini-4-neon","effort":"medium"}' "$out"
  eq proposals '{"acme/app#42":{"route":"ship","answer":null,"size":"M"}}' "$(fs_state .proposals)"
}

t_fs_proposed_use_wins() {
  # Given: a run of unlabeled #42, max effort for all
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_start 42
  fs_go change acme/app use all --effort max
  # When
  fs_go proposed acme/app 42 grill
  # Then
  eq exit 0 "$code"
  eq stdout '{"ref":"acme/app#42","label":"#42","route":"grill","size":null,"model":"claude-fable-5-2","effort":"max"}' "$out"
}

t_fs_answer_keeps_size() {
  # Given: #42 proposed ship at size S
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_start 42; fs_go proposed acme/app 42 ship --size S
  # When
  fs_go change acme/app answer 42 yes
  # Then
  eq exit 0 "$code"
  eq proposals '{"acme/app#42":{"route":"ship","answer":"ship","size":"S","labeled":"size/S"}}' "$(fs_state .proposals)"
}

t_fs_ship_proposal_size_launches() {
  # Given: unlabeled #42, proposed ship at size S, answered yes, then rated
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_start 42; fs_go proposed acme/app 42 ship --size S; fs_go change acme/app answer 42 yes
  fs_go rated acme/app 42 --unknowns low a --stakes low b
  # When
  fs_go check acme/app
  # Then
  eq exit 0 "$code"
  has stdout '"command":"ship","mode":"","model":"gemini-4-neon","model_from":"default","effort":"medium","effort_from":"default","reason":"size S"' "$out"
  has stdout ',"fallback":{"model":"claude-opus-5-5","effort":"high"}}' "$out"
}

t_fs_label_wins_proposal_size() {
  # Given: #42 proposed unsure at size S, then labelled size/L
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_start 42; fs_go proposed acme/app 42 unsure --size S
  fs_issue 42 OPEN '["size/L","difficulty/medium"]'
  # When
  fs_go check acme/app
  # Then
  eq exit 0 "$code"
  has stdout '"model":"claude-opus-5-5","model_from":"default","effort":"high","effort_from":"default","reason":"size L"' "$out"
}

t_fs_grill_answer_starts() {
  # Given: unlabeled #42, proposed grill, answered yes
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_start 42; fs_go proposed acme/app 42 grill; fs_go change acme/app answer 42 yes
  eq "answer exit" 0 "$code"
  # When
  fs_go check acme/app
  # Then
  has stdout '"message":"$grill --here #42"' "$out"
  has stdout '"stage":"seed"' "$out"
  eq threads '[{"ref":"acme/app#42","stage":"seed","status":"pending"}]' "$(fs_state '[.threads[] | {ref, stage, status}]')"
}

t_fs_ship_answer_starts() {
  # Given: unlabeled #42, answered ship at size S with no proposal, then rated
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_start 42; fs_go change acme/app answer 42 ship --size S
  eq "answer exit" 0 "$code"
  fs_go rated acme/app 42 --unknowns low a --stakes low b
  # When
  fs_go check acme/app
  # Then
  has stdout '"message":"$ship --here #42"' "$out"
}

t_fs_unrated_waits() {
  # Given: a run of #42 "Export orders", open, label size/S alone
  fs_setup; fs_issue 42 OPEN '["size/S"]'; fs_start 42
  # When
  fs_go check acme/app
  # Then
  has stdout '"starts":[]' "$out"
  has stdout '"rate":[{"ref":"acme/app#42","label":"#42","title":"Export orders"}]' "$out"
}

t_fs_rated_starts_on_level() {
  # Given: a run of #42, label size/S alone; one check ran; #42 rated
  fs_setup; fs_issue 42 OPEN '["size/S"]'; fs_start 42
  fs_go check acme/app
  fs_go rated acme/app 42 --unknowns high x --stakes high y
  eq "rated exit" 0 "$code"
  # When
  fs_go check acme/app
  # Then
  has stdout '"model":"gemini-4-neon","model_from":"default","effort":"high"' "$out"
  has stdout '"rate":[]' "$out"
}

t_fs_failed_rating_starts_high() {
  # Given: a run of #42, label size/S alone; one check ran; its rating failed
  fs_setup; fs_issue 42 OPEN '["size/S"]'; fs_start 42
  fs_go check acme/app
  fs_go rated acme/app 42 --failed "no answer in 2 minutes"
  eq "rated exit" 0 "$code"
  # When
  fs_go check acme/app
  # Then
  has stdout '"effort":"medium","effort_from":"default"' "$out"
}

t_fs_ship_yes_rates() {
  # Given: a run of unlabeled #44, proposed ship at size S with its rating
  fs_setup; fs_issue 44 OPEN '[]'; fs_start 44
  fs_go proposed acme/app 44 ship --size S --unknowns low a --stakes high b
  # When
  fs_go change acme/app answer 44 yes
  # Then
  eq "store and comments" '{"44":["difficulty/medium","size/S"]}|1' "$(fs_store 44)|$(cat "$FAKE_GH/issue-comment.calls")"
}

t_fs_ready_to_build_ships() {
  # Given: a run of #42 "[refactor] Tidy the board", open, ready-to-build and difficulty/easy with no size label
  fs_setup; fs_issue 42 OPEN '["ready-to-build","difficulty/easy"]' '[]' '[]' '[]' "[refactor] Tidy the board"; fs_start 42
  # When
  fs_go check acme/app
  # Then
  eq exit 0 "$code"
  has stdout '"message":"$ship --here #42"' "$out"
  has stdout '"effort":"high"' "$out"
  has stdout '"stage":"ticket"' "$out"
  eq chip refactor "$(fs_board -r '.issues[0].chip')"
}

t_fs_quiet_thread_restart_action() {
  # Given: a run of #42 whose /ship thread t42 completed its turn on 2026-10-28 and has been quiet since
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42; fs_record 42 ticket t42 ship
  echo '[{"threadId":"t42","status":"completed","updatedAt":"2026-10-28T12:00:00.000Z"}]' > "$T/t3-threads.json"
  # When
  fs_go check acme/app
  # Then
  eq row '{"mark":"you","action":"No change: say restart #42"}' "$(jq -c '.issues[0] | {mark, action}' <<<"$out")"
  lacks stdout '"wake"' "$out"
}

t_fs_yes_writes_labels() {
  # Given: unlabeled #42 to #45, proposed grill, triage, ship at S, and task
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_issue 43 OPEN '[]'; fs_issue 44 OPEN '[]'; fs_issue 45 OPEN '[]'
  fs_start 42 43 44 45
  fs_go proposed acme/app 42 grill; fs_go proposed acme/app 43 triage
  fs_go proposed acme/app 44 ship --size S; fs_go proposed acme/app 45 task
  # When
  fs_go change acme/app answer all yes
  # Then
  eq exit 0 "$code"
  eq stdout "labeled #42 seed
labeled #43 bug
labeled #44 size/S
labeled #45 manual" "$out"
  eq store '{"42":["p1","seed"],"43":["bug"],"44":["size/S"],"45":["manual"]}' "$(fs_store 42 43 44 45)"
}

t_fs_no_label_answers() {
  # Given: unlabeled #42 to #45
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_issue 43 OPEN '[]'; fs_issue 44 OPEN '[]'; fs_issue 45 OPEN '[]'
  fs_start 42 43 44 45
  local a got=""
  for a in "42 close" "43 skip" "44 ready-pr" "45 cut"; do
    # When
    # shellcheck disable=SC2086 # the issue and the answer, as two words
    fs_go change acme/app answer $a
    got="$got[$code:$out]"
  done
  # Then
  eq answers "[0:][0:][0:][0:]" "$got"
  eq store '{"42":["p1"],"43":[],"44":[],"45":[]}' "$(fs_store 42 43 44 45)"
}

t_fs_ship_answer_size_starts() {
  # Given: unlabeled #42, proposed grill
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_start 42; fs_go proposed acme/app 42 grill
  # When
  fs_go change acme/app answer 42 ship --size M
  eq "answer stdout" "labeled #42 size/M" "$out"
  eq proposal '{"route":"grill","answer":"ship","size":"M","labeled":"size/M"}' "$(fs_state '.proposals["acme/app#42"]')"
  fs_go rated acme/app 42 --unknowns low a --stakes low b
  fs_go check acme/app
  # Then
  has stdout '"message":"$ship --here #42"' "$out"
  has stdout '"effort":"medium"' "$out"
}

t_fs_changed_answer_swaps_label() {
  # Given: unlabeled #42 answered grill, so the store gave it seed
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_start 42; fs_go proposed acme/app 42 grill; fs_go change acme/app answer 42 yes
  # When
  fs_go change acme/app answer 42 ship --size M
  # Then
  eq exit 0 "$code"
  eq stdout "labeled #42 size/M, took off seed" "$out"
  eq store '{"42":["p1","size/M"]}' "$(fs_store 42)"
}

t_fs_teammate_label_stays() {
  # Given: #42 proposed grill; a teammate labels it seed before the yes
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_start 42; fs_go proposed acme/app 42 grill
  fs_issue 42 OPEN '["p1","seed"]'; fs_go change acme/app answer 42 yes
  # When
  fs_go change acme/app answer 42 ship --size M
  # Then
  eq exit 0 "$code"
  eq store '{"42":["p1","seed"]}' "$(fs_store 42)"
}

t_fs_removed_label_not_owned() {
  # Given: #42 answered grill, so it got seed; seed came off in the store,
  # the user skipped it, and someone put seed back
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_start 42; fs_go proposed acme/app 42 grill; fs_go change acme/app answer 42 yes
  fs_issue 42 OPEN '["p1"]'; fs_go change acme/app answer 42 skip
  fs_issue 42 OPEN '["p1","seed"]'
  # When
  fs_go change acme/app answer 42 triage
  # Then
  eq exit 0 "$code"
  eq store '{"42":["p1","seed"]}' "$(fs_store 42)"
}

t_fs_all_yes() {
  # Given: #42 proposed grill, #43 proposed triage and answered close, #44 unsure
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_issue 43 OPEN '[]'; fs_issue 44 OPEN '[]'; fs_start 42 43 44
  fs_go proposed acme/app 42 grill; fs_go proposed acme/app 43 triage; fs_go proposed acme/app 44 unsure
  fs_go change acme/app answer 43 close
  # When
  fs_go change acme/app answer all yes
  # Then
  eq exit 0 "$code"
  eq answers '{"acme/app#42":"grill","acme/app#43":"close","acme/app#44":null}' "$(fs_state '.proposals | map_values(.answer)')"
}

t_fs_answered_waits_blocker() {
  # Given: unlabeled #42, blocked by open #41, answered grill
  fs_setup; fs_issue 42 OPEN '["p1"]' '[{"number":41,"state":"OPEN"}]'; fs_start 42; fs_go change acme/app answer 42 grill
  # When
  fs_go check acme/app
  # Then
  has stdout '"starts":[]' "$out"
  has stdout '"blocked_by":["acme/app#41"]' "$out"
  has stdout '"answer":"grill"' "$out"
}

t_fs_close_answer() {
  # Given: unlabeled #42, proposed close, answered yes
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_start 42; fs_go proposed acme/app 42 close; fs_go change acme/app answer 42 yes
  # When
  fs_go check acme/app
  # Then
  has stdout '"starts":[]' "$out"
  has stdout '"propose":[]' "$out"
  has stdout '"answer":"close"' "$out"
  has stdout '"done":false' "$out"
  eq writes "" "$(cat "$FAKE_GH"/*.args | grep -vE '^(api graphql|repo view|api repos/[^ ]*/issues\?state=open)' || true)"
  lacks stdout '"wake"' "$out"
}

t_fs_answers_survive_resume() {
  # Given: #42 proposed task and answered yes; the run stopped and resumed
  fs_setup; fs_issue 42 OPEN '["p1"]'; fs_start 42; fs_go proposed acme/app 42 task; fs_go change acme/app answer 42 yes
  fs_go timer acme/app stop; fs_in f2 resume acme/app --env e1
  # When
  fs_in f2 check acme/app
  # Then
  has stdout '"propose":[]' "$out"
  has stdout '"answer":"task"' "$out"
  has stdout '"message":"$complete-task --ready --here #42"' "$out"
}

t_fs_board_one_file() {
  # Given: a run of #42, size/S
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42
  # When
  fs_go check acme/app; fs_go check acme/app
  # Then
  eq files "$(printf 'board.html\nboard.json\nstate.json')" "$(ls -A "$(fs_run)")"
}

t_fs_start_copies_page() {
  # Given: #42 open, size/S
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'
  # When
  fs_go start acme/app --skill ship-set --name "#42" --env e1 42
  # Then
  eq page "1 e1" "$(grep -c "<meta name=\"orchestrate-run\" content=\"acme/app/$(basename "$(fs_run)")\">" "$(fs_run)/board.html") $(fs_state -r .env)"
}

t_fs_removed_read_fails() {
  # Given: a run of #42 and #44, #44 removed, and the read of the removed fails
  fs_setup; fs_issue 44 OPEN '["size/S","difficulty/easy"]'; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42 44; fs_go change acme/app remove 44
  printf 'HTTP 502: Bad gateway\n' > "$FAKE_GH/graphql.3.fail"
  # When
  fs_go check acme/app
  # Then
  eq "exit and cards" '0 [42] 0' "$code $(fs_board -c '[.issues[].number]') $(fs_state .timer.fails)"
}

t_fs_removed_deleted() {
  # Given: a run of #42 and #44, #44 removed, then deleted
  fs_setup; fs_issue 44 OPEN '["size/S","difficulty/easy"]'; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42 44; fs_go change acme/app remove 44
  rm "$T/issues/44.json"; fs_issue 42 OPEN '["size/S","difficulty/easy"]'
  # When
  fs_go check acme/app
  # Then
  eq "exit and cards" '0 [42]' "$code $(fs_board -c '[.issues[].number]')"
}

t_fs_removed_starts_nothing() {
  # Given: a run of #42 and #44, both size/S, then #44 removed
  fs_setup; fs_issue 44 OPEN '["size/S","difficulty/easy"]'; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42 44; fs_go change acme/app remove 44
  # When
  fs_go check acme/app
  # Then
  eq started '["acme/app#42"]' "$(fs_state '[.threads[] | .ref]')"
}

t_fs_check_records_time() {
  # Given: a run of #42, size/S
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42
  # When
  fs_go check acme/app
  # Then
  eq health '{"time":true,"why":null}' "$(fs_state '{time: (.timer.checked_at | test("^2[0-9]{3}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z$")), why: .timer.why}')"
}

t_fs_resume_copies_page() {
  # Given: a stopped run of #42 whose board page is old
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42; fs_go timer acme/app stop
  printf 'old\n' > "$(fs_run)/board.html"
  # When
  fs_in f2 resume acme/app --env e2
  # Then
  eq page "1 e2" "$(grep -c "<meta name=\"orchestrate-run\" content=\"acme/app/$(basename "$(fs_run)")\">" "$(fs_run)/board.html") $(fs_state -r .env)"
}

# fs_two_runs: run A of #42 led by f1, its folder 20200101T000000Z, and run B
# of #43 led by f2, the newest.
fs_two_runs() {
  fs_start 42; mv "$(fs_run)" "$T/orchestrate/acme-app/20200101T000000Z"
  fs_in f2 start acme/app --skill ship-set --name "#43" --env e1 43; eq "B start exit" 0 "$code"
}

# fs_sets: each run's set, oldest run first.
fs_sets() { jq -sc 'map(.set)' "$T"/orchestrate/acme-app/*/state.json; }

t_fs_lead_thread_run() {
  # Given: #42, #43, and #44, open, size/S; run A of #42 led by f1, run B of #43 led by f2
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_issue 43 OPEN '["size/S","difficulty/easy"]'; fs_issue 44 OPEN '["size/S","difficulty/easy"]'; fs_two_runs
  # When: said in f1
  fs_go change acme/app add 44
  # Then
  eq sets '[["acme/app#42","acme/app#44"],["acme/app#43"]]' "$(fs_sets)"
}

t_fs_no_lead_stops() {
  # Given: #42, #43, and #44, open, size/S; run A of #42 led by f1, run B of #43 led by f2
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_issue 43 OPEN '["size/S","difficulty/easy"]'; fs_issue 44 OPEN '["size/S","difficulty/easy"]'; fs_two_runs
  # When: said in f9, which leads no run
  fs_in f9 change acme/app add 44
  # Then
  eq result '1 [["acme/app#42"],["acme/app#43"]]' "$code $(fs_sets)"
}

t_fs_watcher_own_run() {
  # Given: #42 and #43, open, size/S; run A of #42 led by f1, its watcher
  # token t; run B of #43 led by f2, the newest; T3 lists f1 as completed; the
  # loop's wait returns once and fails the second time, so the loop runs one pass
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_issue 43 OPEN '["size/S","difficulty/easy"]'
  fs_start 42; fs_set_state '.timer.watcher = {token: "t", pid: null}'
  mv "$(fs_run)" "$T/orchestrate/acme-app/20200101T000000Z"
  fs_in f2 start acme/app --skill ship-set --name "#43" --env e1 43; eq "B start exit" 0 "$code"
  fs_orchestrator completed
  printf '#!/usr/bin/env bash\n[ "${1%%%%.*}" -ge 60 ] || exit 0\n[ ! -e "%s/slept" ] || exit 1\n: > "%s/slept"\n' "$T" "$T" > "$T/bin/sleep"
  # When
  fs_go watch acme/app --loop "$T/orchestrate/acme-app/20200101T000000Z" t
  # Then
  eq sends "thread send f1 \$ship-set check" "$(fs_sends)"
}

t_fs_two_runs_two_pages() {
  # Given: a run of #42, stopped, then a second run of #42
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42; fs_go timer acme/app stop
  local first="$T/orchestrate/acme-app/20200101T000000Z"; mv "$(fs_run)" "$first"
  fs_go resume acme/app --env e1; fs_go timer acme/app stop; fs_start 42
  # When
  local diff=same; cmp -s "$first/board.html" "$(fs_run)/board.html" || diff=differ
  # Then
  eq pages differ "$diff"
}

# fs_settle_run: a run of #42, size/S now, whose triage thread t42 finished
# turn r1 and is not settled.
fs_settle_run() {
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42; fs_record 42 bug t42 triage
  echo '[{"threadId":"t42","status":"completed","settled":false,"latestRunId":"r1"}]' > "$T/t3-threads.json"
}

# fs_settle_of <thread> <jq>: that jq on the settle verdict of the thread's record.
fs_settle_of() { fs_state --arg t "$1" "[.threads[] | select(.thread == \$t) | .settle | $2]"; }

t_fs_settle_triage_listed() {
  # Given: #42 moved from bug to ticket; its triage thread t42 finished and is not settled
  fs_settle_run
  # When
  fs_go check acme/app
  # Then
  eq line '{"settles":[{"ref":"acme/app#42","label":"#42","stage":"bug","command":"triage","thread":"t42","link":"[i42](t3-thread://v1/t42)","status":"completed","run":"r1","now":"ticket"}],"changed":true}' \
    "$(jq -c '{settles, changed}' <<<"$out")"
}

t_fs_settle_grill_listed() {
  # Given: #44 moved from seed to ticket; its grill thread t44 finished turn r7
  fs_setup; fs_issue 44 OPEN '["size/M","difficulty/medium"]'; fs_start 44; fs_record 44 seed t44 grill
  echo '[{"threadId":"t44","status":"completed","settled":false,"latestRunId":"r7"}]' > "$T/t3-threads.json"
  # When
  fs_go check acme/app
  # Then
  eq settles '[{"ref":"acme/app#44","command":"grill","run":"r7","now":"ticket"}]' "$(jq -c '[.settles[] | {ref, command, run, now}]' <<<"$out")"
}

t_fs_settle_once() {
  # Given: the run settled t42 at r1; the user unsettled it and wrote once more (r2)
  fs_settle_run; fs_go settled acme/app t42 r1
  echo '[{"threadId":"t42","status":"completed","settled":false,"latestRunId":"r2"}]' > "$T/t3-threads.json"
  # When
  fs_go check acme/app
  # Then
  eq settles '[]' "$(jq -c .settles <<<"$out")"
  eq verdict '[{"verdict":"settled","run":"r1","why":null}]' "$(fs_settle_of t42 '{verdict, run, why}')"
}

t_fs_watch_wakes_settle() {
  # Given: #42 went from bug (t1 finished, not settled) to ticket (t2 runs); f1 finished its turn
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_start 42; fs_record 42 bug t1 triage; fs_record 42 ticket t2 ship
  echo '[{"threadId":"f1","status":"completed"},{"threadId":"t1","status":"completed","settled":false,"latestRunId":"r1"},{"threadId":"t2","status":"running","settled":false,"latestRunId":"r1"}]' > "$T/t3-threads.json"
  # When
  fs_go watch acme/app --once
  # Then
  eq line '{"wake":["settle #42"],"woke":true,"sent":[]}' "$out"
  eq sends "thread send f1 \$ship-set check" "$(fs_sends)"
}

# fs_stack_run <n>...: a ship-stack run of these issues, each open and
# size/S, named after the first, with fs_remote's bare repo as origin.
fs_stack_run() {
  fs_setup; local n
  for n in "$@"; do fs_issue "$n" OPEN '["size/S","difficulty/easy"]'; done
  fs_remote
  fs_go start acme/app --skill ship-stack --name "#$1" --env e1 "$@"
  eq "start exit" 0 "$code"
}

# fs_wt <n> <branch> [<from>]: a clone $T/wt<n> of $T/remote.git on a new
# branch made from origin/<from>, main when left out, with one commit that
# writes <n>.txt.
fs_wt() {
  git clone -q "$T/remote.git" "$T/wt$1"
  git -C "$T/wt$1" checkout -q -b "$2" "origin/${3:-main}"
  printf '%s\n' "$1" > "$T/wt$1/$1.txt"
  git -C "$T/wt$1" add "$1.txt"
  git -C "$T/wt$1" -c user.email=t@example.invalid -c user.name=t commit -q -m "$2"
}

# fs_placed_42: a ship-stack run of #42 and #43; #42's feat/42-a placed on
# main; #43's feat/43-b in $T/wt43, made from main, not placed.
fs_placed_42() {
  fs_stack_run 42 43
  fs_wt 42 feat/42-a; fs_go place acme/app 42 "$T/wt42" feat/42-a
  eq "place exit" 0 "$code"
  fs_wt 43 feat/43-b
}

# fs_on_remote <branch>: yes when $T/remote.git has the branch, else no.
fs_on_remote() { if git -C "$T/remote.git" rev-parse -q --verify "refs/heads/$1" >/dev/null; then echo yes; else echo no; fi; }

t_fs_place_empty_stack() {
  # Given: a ship-stack run of #42; feat/42-a in $T/wt42 is one commit on main
  fs_stack_run 42; fs_wt 42 feat/42-a
  # When
  fs_go place acme/app 42 "$T/wt42" feat/42-a
  # Then
  eq exit 0 "$code"
  eq "last line" "BASE main" "$(tail -1 <<<"$out")"
  eq pushed yes "$(fs_on_remote feat/42-a)"
  eq layers '["feat/42-a"]' "$(fs_state '[.stack.layers[].branch]')"
}

t_fs_place_move() {
  # Given: #42 placed on feat/42-a; #43's feat/43-b made from main
  fs_placed_42
  # When
  fs_go place acme/app 43 "$T/wt43" feat/43-b
  # Then
  eq exit 0 "$code"
  eq "last line" "MOVE feat/42-a" "$(tail -1 <<<"$out")"
  eq pushed no "$(fs_on_remote feat/43-b)"
  eq layers '["feat/42-a"]' "$(fs_state '[.stack.layers[].branch]')"
}

t_fs_place_waits_for_lock() {
  # Given: feat/42-a pushed with no layer yet; another holder holds the run's
  # lock, and the first sleep of its wait writes #42's layer and frees it
  fs_stack_run 42 43
  fs_wt 42 feat/42-a; git -C "$T/wt42" push -q origin feat/42-a
  fs_wt 43 feat/43-b
  local rd; rd="$(fs_run)"
  mkdir "$rd/.lock"; echo $$ > "$rd/.lock/pid"
  cat > "$T/bin/sleep" <<EOF
#!/usr/bin/env bash
[ ! -e "$T/waited" ] || exit 0
echo waited > "$T/waited"
jq -c '.stack.layers += [{ref: "acme/app#42", branch: "feat/42-a", base: "main"}]' "$rd/state.json" > "$rd/state.json.new"
mv "$rd/state.json.new" "$rd/state.json"
rm -rf "$rd/.lock"
EOF
  # When
  fs_go place acme/app 43 "$T/wt43" feat/43-b
  # Then
  eq waited waited "$(cat "$T/waited" 2>/dev/null || true)"
  eq exit 0 "$code"
  eq "last line" "MOVE feat/42-a" "$(tail -1 <<<"$out")"
}

t_fs_place_again_keeps_place() {
  # Given: #42 placed on main, #43 not placed
  fs_placed_42
  # When
  fs_go place acme/app 42 "$T/wt42" feat/42-a
  # Then
  eq exit 0 "$code"
  eq "last line" "BASE main" "$(tail -1 <<<"$out")"
  eq layers 1 "$(fs_state '.stack.layers | length')"
}

# fs_blocked_43 <state>: a ship-stack run of #42 and #43, #43 blocked by
# #42 in <state>, with #42's thread t42 started.
fs_blocked_43() {
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_issue 43 OPEN '["size/S","difficulty/easy"]' "[{\"number\":42,\"state\":\"$1\"}]"
  fs_remote
  fs_go start acme/app --skill ship-stack --name "#42" --env e1 42 43
  eq "start exit" 0 "$code"
  fs_record 42 ticket t42 ship
}

t_fs_blocked_by_placed_starts_on_top() {
  # Given: #43 blocked by open #42; #42 placed on feat/42-a
  fs_blocked_43 OPEN
  fs_wt 42 feat/42-a; fs_go place acme/app 42 "$T/wt42" feat/42-a
  eq "place exit" 0 "$code"
  # When
  fs_go check acme/app
  # Then
  local msg; msg="$(jq -r '.starts[0].message' <<<"$out")"
  has message "\$ship --ready --here #43 on feat/42-a --place 'bash " "$msg"
  eq "message end" " place acme/app --thread f1 acme/app#43'" "${msg##*orchestrate.sh}"
}

t_fs_blocked_by_held_waits() {
  # Given: #43 blocked by open #42, which another run started first owns
  fs_setup; fs_issue 42 OPEN '["size/S","difficulty/easy"]'; fs_issue 43 OPEN '["size/S","difficulty/easy"]' '[{"number":42,"state":"OPEN"}]'
  fs_in f2 start acme/app --skill ship-set --name "#42" --env e1 42
  eq "other start exit" 0 "$code"
  fs_set_state '.started_at = "2026-10-01T00:00:00Z"'
  mv "$(fs_run)" "$T/orchestrate/acme-app/20200101T000000Z"
  fs_go start acme/app --skill ship-stack --name "#43" --env e1 42 43
  eq "start exit" 0 "$code"
  # When
  fs_go check acme/app
  # Then
  eq starts '[]' "$(jq -c .starts <<<"$out")"
  eq action "waits for a Place: #42" "$(jq -r '.issues[] | select(.ref == "acme/app#43") | .action' <<<"$out")"
}

t_fs_stack_ship_merge_stops() {
  # Given: a ship-stack run of #42; ship ready is taken
  fs_stack_run 42
  fs_go change acme/app ship ready 42
  eq "ready exit" 0 "$code"
  # When
  fs_go change acme/app ship merge 42
  # Then
  eq exit 1 "$code"
  has stderr "a ship-stack Run merges nothing" "$err"
}

t_fs_stack_start_leaves_out() {
  # Given: #42 open; #44 open with open PR 45; acme/lib#5 open
  fs_setup; fs_lib
  fs_issue 42 OPEN '["size/S","difficulty/easy"]'
  fs_issue 44 OPEN '["size/S","difficulty/easy"]' '[]' '[{"number":45,"url":"https://github.com/acme/app/pull/45","state":"OPEN","createdAt":"2026-10-01T00:00:00Z","body":""}]'
  FS_REPO=lib fs_issue 5 OPEN '["size/S","difficulty/easy"]'
  # When
  fs_go start acme/app --skill ship-stack --name "#42" --env e1 42 44 acme/lib#5
  # Then
  eq left_out '[{"ref":"acme/app#44","why":"has an open PR https://github.com/acme/app/pull/45"},{"ref":"acme/lib#5","why":"in another repo; a Stack holds one repo"}]' \
    "$(jq -c .left_out <<<"$out")"
}

# fs_stack_epic: a ship-stack run of epic #70, whose open sub-issue #71 is
# size/S.
fs_stack_epic() {
  fs_setup; fs_issue 70 OPEN '[]' '[]' '[]' '[{"number":71,"state":"OPEN"}]' "Order export"
  fs_issue 71 OPEN '["size/S","difficulty/easy"]'
  fs_go start acme/app --skill ship-stack --name "#70" --env e1 70
  eq "start exit" 0 "$code"
}

t_fs_stack_sub_issue_judged() {
  # Given: a ship-stack run of epic #70 with open sub-issue #71
  fs_stack_epic
  # When
  fs_go check acme/app
  # Then
  eq judge '{"ref":"acme/app#71","sub_of":"acme/app#70"}' "$(jq -c '.judge[0] | {ref, sub_of}' <<<"$out")"
  eq changed true "$(jq -c .changed <<<"$out")"
  eq set '["acme/app#70"]' "$(fs_state .set)"
}

# fs_commit <dir> <file> <text>: a commit in <dir> that writes the file.
fs_commit() {
  printf '%s\n' "$3" > "$1/$2"
  git -C "$1" add "$2"
  git -C "$1" -c user.email=t@example.invalid -c user.name=t commit -q -m "$2"
}

# fs_layer_pr <branch> <n> <base> [body] [mergeable] [head] [state]: PR <n>
# of the branch, as `gh pr list --head <branch>` answers: open, mergeable,
# its head the branch's tip on $T/remote.git unless given.
fs_layer_pr() {
  local head="${6:-}"
  [ -n "$head" ] || head="$(git -C "$T/remote.git" rev-parse "$1")"
  jq -cn --arg b "$1" --argjson n "$2" --arg base "$3" --arg body "${4:-}" --arg m "${5:-MERGEABLE}" --arg h "$head" --arg st "${7:-OPEN}" \
    '[{number: $n, url: "https://github.com/acme/app/pull/\($n)", state: $st, baseRefName: $base, headRefOid: $h, mergeable: $m, body: $body}]' \
    > "$FAKE_GH/pr-list.$(printf '%s' "$1" | tr / _).json"
}

# fs_two_layers [body]: a ship-stack run of #42 and #43; #42 placed on
# feat/42-a with PR 52 on main; #43 placed on feat/43-b, whose second commit
# writes app.sh lines 1 to 3, with PR 53 on feat/42-a and the body given.
fs_two_layers() {
  fs_stack_run 42 43
  fs_wt 42 feat/42-a; fs_go place acme/app 42 "$T/wt42" feat/42-a
  eq "place 42 exit" 0 "$code"
  fs_wt 43 feat/43-b feat/42-a; fs_commit "$T/wt43" app.sh $'a\nb\nc'
  fs_go place acme/app 43 "$T/wt43" feat/43-b
  eq "place 43 exit" 0 "$code"
  fs_layer_pr feat/42-a 52 main
  fs_layer_pr feat/43-b 53 feat/42-a "${1:-}"
}

t_fs_followup_names_layer() {
  # Given: PR 53 lists follow-up #60, a bug on app.sh:2, a line #43 wrote
  fs_two_layers $'## Follow-ups\n- #60: wrong exit code'
  fs_issue 60 OPEN '["bug"]' '[]' '[]' '[]' "Wrong exit code" 'Seen: app.sh:2 exits 0 on a bad flag.'
  # When
  fs_go check acme/app
  # Then
  eq judge '{"ref":"acme/app#60","lines":["app.sh:2"],"in_diff":true,"layer_pr":"https://github.com/acme/app/pull/53"}' \
    "$(jq -c '.judge[0] | {ref, lines, in_diff, layer_pr}' <<<"$out")"
}

t_fs_judged_in_and_out() {
  # Given: PR 53 lists follow-ups #60, a bug on a line #43 wrote, and #61, a seed; checked once
  fs_two_layers $'## Follow-ups\n- #60: wrong exit code\n- #61: dark mode'
  fs_issue 60 OPEN '["bug"]' '[]' '[]' '[]' "Wrong exit code" 'Seen: app.sh:2 exits 0 on a bad flag.'
  fs_issue 61 OPEN '["seed"]' '[]' '[]' '[]' "Dark mode" 'Dark mode for the board.'
  fs_go check acme/app
  # When
  fs_go judged acme/app 60 in "a flaw #43 made"
  eq "in exit" 0 "$code"
  fs_go judged acme/app 61 out "a new idea"
  # Then
  eq exit 0 "$code"
  eq set '["acme/app#60"]' "$(fs_state '[.set[] | select(. == "acme/app#60")]')"
  eq repairs '"https://github.com/acme/app/pull/53"' "$(fs_state '.stack.repairs["acme/app#60"]')"
  eq why '"a new idea"' "$(fs_state '.stack.why["acme/app#61"]')"
  eq removed true "$(fs_state '.removed | index(["acme/app#61"]) != null')"
}

t_fs_asked_waits() {
  # Given: a ship-stack run of epic #70 with open sub-issue #71, checked once
  fs_stack_epic; fs_go check acme/app
  # When
  fs_go judged acme/app 71 ask "is the CSV menu part of this Stack?"
  eq "ask exit" 0 "$code"
  fs_go check acme/app
  # Then
  eq judge '[]' "$(jq -c .judge <<<"$out")"
  eq asked '"is the CSV menu part of this Stack?"' "$(fs_state '.stack.judging["acme/app#71"].asked')"
  eq set '["acme/app#70"]' "$(fs_state .set)"
}

t_fs_remove_after_place() {
  # Given: #42 placed on feat/42-a; #43, with no Place, removed
  fs_placed_42
  fs_go change acme/app remove 43
  eq "remove 43 exit" 0 "$code"
  # When
  fs_go change acme/app remove 42
  # Then
  eq exit 1 "$code"
  has stderr "#42 has its Place in the Stack; it stays" "$err"
  eq set '["acme/app#42"]' "$(fs_state .set)"
}

t_fs_watch_wakes_judge() {
  # Given: a ship-stack run of epic #70 with open sub-issue #71; the lead
  # thread f1 is done with its turn; the watcher's token is t
  fs_stack_epic
  echo '[{"threadId":"f1","status":"completed"}]' > "$T/t3-threads.json"
  fs_set_state '.timer.watcher = {token: "t", pid: null}'
  # When
  fs_go watch acme/app --once --token t
  # Then
  has sends "thread send f1 \$ship-stack check" "$(cat "$T/t3-sends.log" 2>/dev/null || true)"
  eq judging '["acme/app#71"]' "$(fs_state '.stack.judging | keys')"
}

t_fs_layer_clash_leave_above() {
  # Given: #42 and #43 placed; #43's thread t43 done with its turn; PR 53
  # clashes with feat/42-a at head aaa; the watcher's token is t
  fs_two_layers
  fs_layer_pr feat/43-b 53 feat/42-a "" CONFLICTING aaa
  fs_record 43 ticket t43 ship
  echo '[{"threadId":"t43","status":"completed"}]' > "$T/t3-threads.json"
  fs_set_state '.timer.watcher = {token: "t", pid: null}'
  # When
  fs_go watch acme/app --once --token t
  # Then
  has sends "thread send t43 \$ready-pr --here https://github.com/acme/app/pull/53 --leave-above" "$(cat "$T/t3-sends.log" 2>/dev/null || true)"
  eq pr 53 "$(fs_board '.issues[] | select(.ref == "acme/app#43") | .pr.number')"
}

t_fs_stack_link_once() {
  # Given: #42 and #43 placed, PRs 52 and 53 open; GitHub makes stack 7;
  # the watcher's token is t
  fs_two_layers
  echo '{"number":7}' > "$FAKE_GH/stacks.json"
  fs_set_state '.timer.watcher = {token: "t", pid: null}'
  # When
  fs_go watch acme/app --once --token t
  fs_go watch acme/app --once --token t
  # Then
  eq calls 1 "$(cat "$FAKE_GH/stacks.calls")"
  has args "pull_requests[]=52" "$(cat "$FAKE_GH/stacks.args")"
  has args "pull_requests[]=53" "$(cat "$FAKE_GH/stacks.args")"
  eq number 7 "$(fs_state '.stack.link.number')"
}

t_fs_stack_link_fails() {
  # Given: #42 and #43 placed, PRs 52 and 53 open; GitHub has no stacks API
  fs_two_layers
  echo 'HTTP 404: Not Found' > "$FAKE_GH/stacks.fail"
  # When
  fs_go check acme/app
  # Then
  eq exit 0 "$code"
  eq why '"HTTP 404: Not Found"' "$(fs_state '.stack.link.why')"
}

t_fs_repair_comment() {
  # Given: #60 judged in as a repair of PR 52, placed on fix/60-exit, its PR 54 open
  fs_stack_run 42 60
  fs_set_state '.stack.repairs["acme/app#60"] = "https://github.com/acme/app/pull/52"'
  fs_wt 60 fix/60-exit; fs_go place acme/app 60 "$T/wt60" fix/60-exit
  eq "place exit" 0 "$code"
  fs_layer_pr fix/60-exit 54 main
  echo 'https://github.com/acme/app/pull/54#issuecomment-1' > "$FAKE_GH/pr-comment.json"
  # When
  fs_go check acme/app
  fs_go check acme/app
  # Then
  eq args "pr comment https://github.com/acme/app/pull/54 --body Repairs https://github.com/acme/app/pull/52" "$(cat "$FAKE_GH/pr-comment.args")"
}

# fs_ready [merge state] [conclusion]: the fake gh answers ready.sh reads for
# every PR: open, mergeable, the merge state, CLEAN unless given, one check
# of the conclusion, SUCCESS unless given, no required checks, and no review
# threads, comments, reviews, or reactions. The threads go into the same
# graphql.json as the issues, so it comes after the last fs_issue.
fs_ready() {
  jq -n --arg ms "${1:-CLEAN}" --arg c "${2:-SUCCESS}" '{url: "https://github.com/acme/app/pull/52", state: "OPEN", isDraft: false,
    baseRefName: "main", headRefOid: "abc1234def5678", mergeable: "MERGEABLE", mergeStateStatus: $ms, reviewDecision: "",
    statusCheckRollup: [{__typename: "CheckRun", name: "check", status: "COMPLETED", conclusion: $c}]}' > "$FAKE_GH/pr-view.json"
  echo '{"protection":{"required_status_checks":{"contexts":[]}}}' > "$FAKE_GH/branch.json"
  echo '[]' > "$FAKE_GH/rules.json"
  echo '{"login":"author"}' > "$FAKE_GH/user.json"
  local k
  for k in issue-comments reviews reactions; do echo '[]' > "$FAKE_GH/$k.json"; done
  jq '.data.repository.pullRequest = {reviewThreads: {pageInfo: {hasNextPage: false, endCursor: null}, nodes: []}}' \
    "$FAKE_GH/graphql.json" > "$FAKE_GH/graphql.new" && mv "$FAKE_GH/graphql.new" "$FAKE_GH/graphql.json"
}

# fs_done_threads <n>...: each issue's ticket thread t<n> started and done
# with its turn.
fs_done_threads() {
  local n ts="[]"
  for n in "$@"; do
    fs_record "$n" ticket "t$n" ship
    ts="$(jq -c --arg t "t$n" '. + [{threadId: $t, status: "completed"}]' <<<"$ts")"
  done
  echo "$ts" > "$T/t3-threads.json"
}

# fs_one_layer [text]: a ship-stack run of #42, placed on feat/42-a with PR
# 52 open, its thread done, every PR ready; with text, feat/42-a also writes
# main.txt with it.
fs_one_layer() {
  fs_stack_run 42; fs_wt 42 feat/42-a
  [ -z "${1:-}" ] || fs_commit "$T/wt42" main.txt "$1"
  fs_go place acme/app 42 "$T/wt42" feat/42-a
  eq "place exit" 0 "$code"
  fs_layer_pr feat/42-a 52 main
  fs_done_threads 42; fs_ready CLEAN
  fs_set_state '.timer.watcher = {token: "t", pid: null}'
}

# fs_two_ready: a ship-stack run of #42 and #43, placed on feat/42-a and
# feat/43-b, one commit each, PRs 52 and 53 open, threads done, every PR
# ready.
fs_two_ready() {
  fs_stack_run 42 43
  fs_wt 42 feat/42-a; fs_go place acme/app 42 "$T/wt42" feat/42-a
  eq "place 42 exit" 0 "$code"
  fs_wt 43 feat/43-b feat/42-a; fs_go place acme/app 43 "$T/wt43" feat/43-b
  eq "place 43 exit" 0 "$code"
  fs_layer_pr feat/42-a 52 main; fs_layer_pr feat/43-b 53 feat/42-a
  fs_done_threads 42 43; fs_ready CLEAN
}

t_fs_pass_due_bottom() {
  # Given: #42 placed and ready; then main moves on
  fs_one_layer; fs_push main.txt "main moves"
  # When
  fs_go check acme/app
  # Then
  eq catch_up '{"ref":"acme/app#42","label":"#42","pr":"https://github.com/acme/app/pull/52","branch":"feat/42-a","onto":"main"}' \
    "$(jq -c .catch_up <<<"$out")"
}

t_fs_catch_up_bottom() {
  # Given: #42 placed and ready, main moved on, and a check found it due
  fs_one_layer; fs_push main.txt "main moves"; fs_go check acme/app
  # When
  fs_go catch-up acme/app
  local first="$out" first_code="$code"
  fs_go catch-up acme/app
  # Then
  eq "first exit" 0 "$first_code"
  has "first stdout" "MOVED https://github.com/acme/app/pull/52 " "$first"
  eq "second exit" 1 "$code"
  eq "second stderr" "stop: no Layer is due to catch up" "$err"
  git -C "$T/remote.git" merge-base --is-ancestor main feat/42-a
  eq head "${first##*..}" "$(git -C "$T/remote.git" rev-parse --short=7 feat/42-a)"
}

t_fs_catch_up_upper() {
  # Given: #42 and #43 placed and ready; a commit pushed to feat/42-a after
  # #43 took its Place
  fs_two_ready
  fs_commit "$T/wt42" fix.txt "a fix"; git -C "$T/wt42" push -q origin feat/42-a
  # When
  fs_go check acme/app
  local due; due="$(jq -r .catch_up.ref <<<"$out")"
  fs_go catch-up acme/app
  # Then
  eq due acme/app#43 "$due"
  has stdout "MOVED https://github.com/acme/app/pull/53 " "$out"
  git -C "$T/remote.git" merge-base --is-ancestor feat/42-a feat/43-b
  eq ahead 1 "$(git -C "$T/remote.git" rev-list --count feat/42-a..feat/43-b)"
}

t_fs_pass_red_layer() {
  # Given: #42 caught up onto main's new tip; then its last run goes red
  fs_one_layer; fs_push main.txt "main moves"; fs_go check acme/app
  fs_go catch-up acme/app
  eq "catch-up exit" 0 "$code"
  fs_ready CLEAN FAILURE
  # When
  fs_go watch acme/app --once --token t
  # Then
  has sends "thread send t42 \$ready-pr --here https://github.com/acme/app/pull/52 --leave-above" "$(cat "$T/t3-sends.log" 2>/dev/null || true)"
  eq at 0 "$(fs_state '.stack.pass.at')"
}

t_fs_pass_clash() {
  # Given: feat/42-a and main's new commit both write line 1 of main.txt; a
  # check found #42 due
  fs_one_layer "the layer's line"; fs_push main.txt "main moves"; fs_go check acme/app
  # When
  fs_go catch-up acme/app
  local moved="$out" moved_code="$code"
  fs_go watch acme/app --once --token t
  # Then
  eq "catch-up exit" 1 "$moved_code"
  eq "catch-up stdout" "CLASH https://github.com/acme/app/pull/52: main.txt" "$moved"
  has sends "thread send t42 \$ready-pr --here https://github.com/acme/app/pull/52 --leave-above" "$(cat "$T/t3-sends.log" 2>/dev/null || true)"
  eq at 0 "$(fs_state '.stack.pass.at')"
}

t_fs_pass_rechecks_lower() {
  # Given: #42 caught up onto main's new tip and the pass moved on to #43;
  # then main moves again while #43 catches up
  fs_two_ready; fs_push main.txt "main moves"; fs_go check acme/app
  fs_go catch-up acme/app; fs_go check acme/app
  fs_push main2.txt "main moves again"
  fs_go catch-up acme/app
  # When
  fs_go check acme/app
  # Then
  eq done false "$(jq -c .done <<<"$out")"
  eq due acme/app#42 "$(jq -r .catch_up.ref <<<"$out")"
  eq at 0 "$(fs_state '.stack.pass.at')"
}

t_fs_catch_up_after_own_rebase() {
  # Given: #42 and #43 placed and ready; #42 adds obsolete.txt and #43's own
  # thread rebases onto it; a check runs; then #42 deletes the file
  fs_two_ready
  fs_commit "$T/wt42" obsolete.txt old; git -C "$T/wt42" push -q origin feat/42-a
  git -C "$T/wt43" fetch -q origin feat/42-a
  git -C "$T/wt43" -c user.email=t@example.invalid -c user.name=t rebase -q origin/feat/42-a
  git -C "$T/wt43" push -q --force-with-lease origin feat/43-b
  fs_go check acme/app
  git -C "$T/wt42" rm -q obsolete.txt
  git -C "$T/wt42" -c user.email=t@example.invalid -c user.name=t commit -q -m "drop obsolete"
  git -C "$T/wt42" push -q origin feat/42-a
  fs_go check acme/app
  local due; due="$(jq -r .catch_up.ref <<<"$out")"
  # When
  fs_go catch-up acme/app
  # Then
  eq due acme/app#43 "$due"
  has stdout "MOVED https://github.com/acme/app/pull/53 " "$out"
  eq obsolete no "$(git -C "$T/remote.git" cat-file -e feat/43-b:obsolete.txt 2>/dev/null && echo yes || echo no)"
  eq ahead 1 "$(git -C "$T/remote.git" rev-list --count feat/42-a..feat/43-b)"
}

t_fs_catch_up_keeps_onto_tip() {
  # Given: #42 placed and ready, main moved on, and a check found it due;
  # the remote moves main again once the move pushes feat/42-a
  fs_one_layer; fs_push main.txt "main moves"; fs_go check acme/app
  local tip; tip="$(git -C "$T/remote.git" rev-parse main)"
  cat > "$T/remote.git/hooks/post-receive" <<'HOOK'
#!/usr/bin/env bash
while read -r _ _ ref; do
  [ "$ref" = refs/heads/feat/42-a ] || continue
  later="$(GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid \
    git commit-tree -p refs/heads/main -m later 'refs/heads/main^{tree}')"
  git update-ref refs/heads/main "$later"
done
HOOK
  chmod +x "$T/remote.git/hooks/post-receive"
  git -C "$T/remote.git" config core.hooksPath "$T/remote.git/hooks"
  # When
  fs_go catch-up acme/app
  # Then
  eq on "$tip" "$(fs_state -r '.stack.layers[0].on')"
}

t_fs_pass_rechecks_ready() {
  # Given: #42 and #43 placed and ready, and a check that passed both; then
  # #42's last run goes red
  fs_two_ready; fs_go check acme/app
  eq "first done" true "$(jq -c .done <<<"$out")"
  fs_ready CLEAN FAILURE
  # When
  fs_go check acme/app
  # Then
  eq done false "$(jq -c .done <<<"$out")"
  eq at 0 "$(fs_state '.stack.pass.at')"
}

t_fs_stack_empty_done() {
  # Given: a ship-stack run whose one issue already has an open PR, so the
  # start leaves it out and no Layer is ever placed
  fs_setup
  fs_issue 44 OPEN '["size/S","difficulty/easy"]' '[]' '[{"number":45,"url":"https://github.com/acme/app/pull/45","state":"OPEN","createdAt":"2026-10-01T00:00:00Z","body":""}]'
  fs_remote
  fs_go start acme/app --skill ship-stack --name "#44" --env e1 44
  eq "start exit" 0 "$code"
  # When
  fs_go check acme/app
  # Then
  eq done true "$(jq -c .done <<<"$out")"
}

# fs_stack_done: fs_two_ready with #61 left out as a new idea, checked once.
fs_stack_done() {
  fs_two_ready
  fs_set_state '.removed += ["acme/app#61"] | .stack.why["acme/app#61"] = "a new idea"'
  fs_go check acme/app
}

t_fs_stack_done() {
  # Given: #42 and #43 placed, PRs ready, none behind; #61 left out as a new idea
  fs_two_ready
  fs_set_state '.removed += ["acme/app#61"] | .stack.why["acme/app#61"] = "a new idea"'
  # When
  fs_go check acme/app
  # Then
  eq done true "$(jq -c .done <<<"$out")"
  eq prs '["https://github.com/acme/app/pull/52","https://github.com/acme/app/pull/53"]' "$(jq -c '.stack.layers | map(.pr)' <<<"$out")"
  eq left_out '[{"label":"#61","why":"a new idea"}]' "$(jq -c .stack.left_out <<<"$out")"
  eq states '["ready","ready"]' "$(fs_board '.stack.layers | map(.state)')"
  eq whys '["a new idea"]' "$(fs_board '.stack.left_out | map(.why)')"
}

t_fs_finish_before_merge() {
  # Given: a done ship-stack run whose PRs 52 and 53 are open
  fs_stack_done
  # When
  fs_go finish acme/app
  # Then
  eq exit 0 "$code"
  eq stdout $'open https://github.com/acme/app/pull/52\nopen https://github.com/acme/app/pull/53' "$out"
  eq "close calls" no "$([ -e "$FAKE_GH/issue-close.calls" ] && echo yes || echo no)"
}

t_fs_finish_after_merge() {
  # Given: a done ship-stack run of epic #70, its sub-issues #71 and #72
  # closed, their Layers' PRs 81 and 82 merged; main moved on since
  fs_setup; fs_issue 70 OPEN '[]' '[]' '[]' '[{"number":71,"state":"CLOSED"},{"number":72,"state":"CLOSED"}]' "Order export"
  fs_issue 71 CLOSED '["size/S","difficulty/easy"]'; fs_issue 72 CLOSED '["size/S","difficulty/easy"]'
  fs_remote
  fs_go start acme/app --skill ship-stack --name "#70" --env e1 70 71 72
  eq "start exit" 0 "$code"
  fs_set_state '.status = "done" | .seen.issues = {"acme/app#70": {ref: "acme/app#70", stage: "epic"}}
    | .stack.layers = [{ref: "acme/app#71", branch: "feat/71-a", base: "main"}, {ref: "acme/app#72", branch: "feat/72-b", base: "feat/71-a"}]'
  fs_layer_pr feat/71-a 81 main "" MERGEABLE aaa MERGED; fs_layer_pr feat/72-b 82 feat/71-a "" MERGEABLE bbb MERGED
  printf '' > "$FAKE_GH/issue-close.json"
  fs_push main.txt "the Stack, merged"
  # When
  fs_go finish acme/app
  # Then
  has stdout "#70 closed" "$out"
  has stdout "main fast-forwarded" "$out"
}

t_fs_done_keeps_chip() {
  # Given: #42 a fix ticket of size S whose title has no type word, checked
  # once; then closed, and the store without #42, as a sweep leaves it
  fs_setup; fs_issue 42 OPEN '["size/S","type/fix"]' '[]' '[]' '[]' 'Chat: a table keeps its header'; fs_start 42
  fs_go check acme/app
  fs_issue 42 CLOSED '[]' '[]' '[]' '[]' 'Chat: a table keeps its header'
  # When
  fs_go check acme/app
  # Then
  eq chip "fix · S" "$(fs_board -r '.issues[] | select(.number == 42) | .chip')"
}

t_fs_closed_no_saved_chip() {
  # Given: #43 a closed fix with no label and no check before; #44 a seed;
  # #45 closed as #43 is, its title with no type word
  fs_setup; fs_issue 43 CLOSED '[]' '[]' '[]' '[]' '[fix] Export orders'; fs_issue 44 OPEN '["seed"]'
  fs_issue 45 CLOSED '[]' '[]' '[]' '[]' 'Chat: a table keeps its header'; fs_start 43 44 45
  # When
  fs_go check acme/app
  # Then
  eq chips "fix ticket" "$(fs_board -r '[.issues[] | select(.number != 44) | .chip] | join(" ")')"
}

cases=(
  "a done card keeps its saved chip|t_fs_done_keeps_chip"
  "a closed issue with no saved chip shows its type|t_fs_closed_no_saved_chip"
  "start writes the run and its set|t_fs_start_writes_run"
  "start writes the run under the default home|t_fs_start_uses_default_home"
  "a free ticket starts ship|t_fs_ticket_starts_ship"
  "a second check starts nothing|t_fs_second_check_starts_nothing"
  "a recorded thread is not started again|t_fs_recorded_thread_not_again"
  "a seed starts grill|t_fs_seed_starts_grill"
  "a bug starts triage|t_fs_bug_starts_triage"
  "a PR from before the run starts ready-pr|t_fs_old_pr_starts_ready_pr"
  "a PR the run opened starts nothing new|t_fs_new_pr_starts_nothing"
  "a task starts complete-task, ready first|t_fs_task_starts_complete_task"
  "a second task waits for the turn|t_fs_second_task_waits"
  "a task in another live run holds the turn|t_fs_other_run_holds_turn"
  "a run whose watcher is gone holds no turn|t_fs_dead_watcher_no_turn"
  "a broken state file in another run stops the check|t_fs_broken_run_stops"
  "another run saved before refs is skipped|t_fs_old_other_run_skipped"
  "a failed task launch frees the turn|t_fs_failed_task_launch_frees_turn"
  "a closed task frees the turn|t_fs_closed_task_frees_turn"
  "an unlabeled issue waits|t_fs_unlabeled_waits"
  "a closed seed is done|t_fs_closed_seed_done"
  "an open blocker holds the issue|t_fs_open_blocker_holds"
  "closed blockers free the issue|t_fs_closed_blockers_free"
  "restart starts a fresh thread|t_fs_restart_fresh_thread"
  "a failed launch is not started again|t_fs_failed_launch_not_again"
  "an epic in the set brings its open sub-issues|t_fs_epic_brings_subs"
  "a follow-up in a PR body joins|t_fs_followup_joins"
  "an epic part in another repo starts there|t_fs_other_repo_part_starts"
  "a repo folder with no T3 project is added|t_fs_other_repo_adds_project"
  "a part with no checkout here asks the user|t_fs_no_checkout_asks"
  "an issue another live run owns waits with its link|t_fs_owned_by_other_run"
  "two runs that hold one issue start it once|t_fs_two_runs_one_start"
  "two runs started in the same second have one owner|t_fs_same_second_runs_one_owner"
  "a second start in a repo with a live run makes a second run|t_fs_second_start_second_run"
  "an issue in two runs of one repo is worked by the run that took it first|t_fs_one_repo_first_run_owns"
  "a check waits while another run's check holds the claims lock|t_fs_check_waits_for_claims_lock"
  "an issue word names a run's repo in any case|t_fs_ref_any_case"
  "add puts an issue in the set|t_fs_add_to_set"
  "a removed issue never rejoins|t_fs_removed_never_rejoins"
  "ship merge for one issue|t_fs_ship_merge_one"
  "ship merge for all leaves started issues|t_fs_ship_merge_all"
  "a failed gh call starts nothing|t_fs_gh_fail_starts_nothing"
  "T3 not answering starts nothing|t_fs_t3_fail_starts_nothing"
  "the check writes nothing to GitHub|t_fs_check_writes_nothing"
  "two open PRs make the issue wait|t_fs_two_prs_waits"
  "all closed ends the run with a summary|t_fs_all_closed_done"
  "an epic with closed sub-issues is done|t_fs_epic_done"
  "sync fast-forwards the checked-out default branch|t_fs_sync_fast_forwards"
  "sync fast-forwards each repo the run worked in|t_fs_sync_each_repo"
  "sync leaves a default branch with its own commits|t_fs_sync_own_commits"
  "sync leaves a default branch whose edits are in the way|t_fs_sync_edits_in_the_way"
  "sync moves the default branch under another checked-out branch|t_fs_sync_other_branch"
  "sync leaves edits in the way with merge.autoStash on|t_fs_sync_edits_in_the_way_autostash"
  "sync leaves an ignored file in the way|t_fs_sync_ignored_file_in_the_way"
  "sync moves main when the fetch refspec leaves it out|t_fs_sync_narrow_fetch_refspec"
  "close-epics closes the open epic of a done run|t_fs_close_epics_closes_done_epic"
  "close-epics stops on a run that is not done|t_fs_close_epics_not_done"
  "close-epics leaves an epic whose sub-issue opened again|t_fs_close_epics_sub_reopened"
  "an epic whose child epic is done ends the run|t_fs_nested_epic_done"
  "close-epics closes an inner epic before its parent|t_fs_close_epics_inner_first"
  "a paused run starts nothing|t_fs_paused_starts_nothing"
  "a quiet watcher check sends nothing|t_fs_watch_quiet"
  "a watcher check fast-forwards the default branch|t_fs_watch_syncs"
  "a watcher check of a branch up to date says nothing|t_fs_watch_up_to_date_quiet"
  "a watcher check claims nothing and records the time|t_fs_watch_claims_nothing"
  "a thread to start wakes the orchestrator|t_fs_watch_wakes_start"
  "a running orchestrator is not woken|t_fs_watch_running_not_woken"
  "the third failed watcher check wakes the orchestrator once|t_fs_watch_third_fail_wakes"
  "start and resume keep the orchestrator thread|t_fs_thread_kept"
  "watch starts one watcher and records it|t_fs_watch_starts"
  "pause ends the watcher|t_fs_pause_ends_watcher"
  "stop ends the watcher|t_fs_stop_ends_watcher"
  "the watcher loop ends when the run is not running|t_fs_watch_loop_ends"
  "stop keeps the state file|t_fs_stop_keeps_state"
  "resume takes the one unfinished run|t_fs_resume_one"
  "resume refuses a run saved before refs|t_fs_old_run_refused"
  "resume with several unfinished runs stops and changes nothing|t_fs_resume_several_stops"
  "resume --run takes the named run|t_fs_resume_named"
  "resume clears the failure alert|t_fs_resume_clears_alert"
  "an unlabeled issue is listed to propose|t_fs_unlabeled_listed"
  "an added unlabeled issue is listed to propose|t_fs_added_unlabeled_listed"
  "proposed prints the model and effort|t_fs_proposed_prints_row"
  "proposed takes the use pick|t_fs_proposed_use_wins"
  "a cut answer asks you to cut it|t_fs_cut_answer"
  "an answer keeps the size|t_fs_answer_keeps_size"
  "a ship proposal launches with its size|t_fs_ship_proposal_size_launches"
  "a size label wins over the proposal's size|t_fs_label_wins_proposal_size"
  "a grill answer starts grill|t_fs_grill_answer_starts"
  "a ship answer starts ship|t_fs_ship_answer_starts"
  "a ready-to-build ticket with no size ships|t_fs_ready_to_build_ships"
  "an unrated ticket is listed and waits|t_fs_unrated_waits"
  "a rated ticket starts on its level|t_fs_rated_starts_on_level"
  "a failed rating starts on medium|t_fs_failed_rating_starts_high"
  "a ship yes writes the difficulty|t_fs_ship_yes_rates"
  "a quiet thread's row says to restart it|t_fs_quiet_thread_restart_action"
  "a yes writes the label that fits|t_fs_yes_writes_labels"
  "close, skip, ready-pr, and cut write no label|t_fs_no_label_answers"
  "a ship answer records its size and starts|t_fs_ship_answer_size_starts"
  "a changed answer swaps the label|t_fs_changed_answer_swaps_label"
  "a teammate's label stays when the answer changes|t_fs_teammate_label_stays"
  "a label gone from the issue is no longer the run's|t_fs_removed_label_not_owned"
  "a new PR keeps the two-PR wait|t_fs_new_pr_keeps_two_prs_wait"
  "a sizeless ship answer is proposed again|t_fs_sizeless_ship_answer_proposes"
  "a saved xxl proposal is proposed again|t_fs_xxl_proposal_proposed_again"
  "all yes takes every sure proposal|t_fs_all_yes"
  "an answered issue waits for its blocker|t_fs_answered_waits_blocker"
  "a close answer starts nothing and writes nothing|t_fs_close_answer"
  "answers survive stop and resume|t_fs_answers_survive_resume"
  "a second check leaves one board file|t_fs_board_one_file"
  "start copies the board page into the run|t_fs_start_copies_page"
  "a failed read of removed issues fails no check|t_fs_removed_read_fails"
  "a deleted removed issue has no card|t_fs_removed_deleted"
  "a removed issue starts nothing|t_fs_removed_starts_nothing"
  "a good check records its time|t_fs_check_records_time"
  "resume copies the board page again|t_fs_resume_copies_page"
  "two runs get two different pages|t_fs_two_runs_two_pages"
  "a command acts on the run its thread leads|t_fs_lead_thread_run"
  "a thread that leads no run stops and changes nothing|t_fs_no_lead_stops"
  "the watcher checks the run it was started for|t_fs_watcher_own_run"
  "a conflicting PR of a finished thread gets /ready-pr|t_fs_conflict_listed"
  "a conflict is sent once per head|t_fs_conflict_once_per_head"
  "a failed /ready-pr send shows on the board|t_fs_conflict_send_failed"
  "a failed /ready-pr send is not sent again|t_fs_conflict_failed_once"
  "a mark wakes once|t_fs_mark_wakes_once"
  "a mark that comes back wakes again|t_fs_mark_comes_back"
  "a failed wake is tried again|t_fs_failed_wake_again"
  "a new head that conflicts again is sent again|t_fs_conflict_new_head"
  "a PR with no conflict is not sent|t_fs_conflict_none"
  "one PR of two issues is sent once|t_fs_conflict_shared_pr"
  "a shared PR goes only to its first issue's thread|t_fs_conflict_shared_owner"
  "a thread gets one conflict per check|t_fs_conflict_one_per_thread"
  "a check sends no conflict|t_fs_check_no_conflict"
  "a finished triage thread whose issue moved on is listed to settle|t_fs_settle_triage_listed"
  "a finished grill thread whose issue moved on is listed to settle|t_fs_settle_grill_listed"
  "a settled thread is not listed again|t_fs_settle_once"
  "the watcher wakes the orchestrator to settle|t_fs_watch_wakes_settle"
  "place pushes a branch on an empty Stack|t_fs_place_empty_stack"
  "place answers MOVE for a branch off the Top|t_fs_place_move"
  "place waits for the run lock and sees the new Top|t_fs_place_waits_for_lock"
  "a placed ticket asks again and keeps its Place|t_fs_place_again_keeps_place"
  "a ticket blocked by a placed ticket starts on the Top|t_fs_blocked_by_placed_starts_on_top"
  "a ticket blocked by a held issue waits|t_fs_blocked_by_held_waits"
  "ship merge stops in a ship-stack run|t_fs_stack_ship_merge_stops"
  "ship-stack start leaves out another repo and an open PR|t_fs_stack_start_leaves_out"
  "a new sub-issue waits for a judgment with its parent|t_fs_stack_sub_issue_judged"
  "a follow-up on an upper Layer's line names that Layer|t_fs_followup_names_layer"
  "judged in joins the set and judged out is left out with its reason|t_fs_judged_in_and_out"
  "an asked issue waits and leaves the judge list|t_fs_asked_waits"
  "remove after a Place changes nothing|t_fs_remove_after_place"
  "the watcher wakes the lead for a new issue to judge|t_fs_watch_wakes_judge"
  "a clashing Layer gets /ready-pr --leave-above|t_fs_layer_clash_leave_above"
  "the second Layer's PR links the Stack once|t_fs_stack_link_once"
  "a failed link leaves the Run going|t_fs_stack_link_fails"
  "a repair Layer's PR names the PR it repairs|t_fs_repair_comment"
  "a behind bottom Layer is due to catch up once all are ready|t_fs_pass_due_bottom"
  "catch-up moves the Layer onto the base branch's tip|t_fs_catch_up_bottom"
  "catch-up moves an upper Layer onto the Layer below|t_fs_catch_up_upper"
  "a red Layer in the pass gets /ready-pr and holds the pass|t_fs_pass_red_layer"
  "a Layer that clashes in the pass gets /ready-pr and holds the pass|t_fs_pass_clash"
  "the Run is done when every Layer is ready and none is behind|t_fs_stack_done"
  "a pass that reached the top catches up a Layer that fell behind again|t_fs_pass_rechecks_lower"
  "a pass that reached the top goes back to a Layer that is no longer ready|t_fs_pass_rechecks_ready"
  "catch-up replays only the Layer's own commits after its thread rebased it|t_fs_catch_up_after_own_rebase"
  "catch-up records the onto tip the move used, not a newer one|t_fs_catch_up_keeps_onto_tip"
  "a ship-stack Run with no Layer is done|t_fs_stack_empty_done"
  "finish before the merge lists the open PRs|t_fs_finish_before_merge"
  "finish after the merge closes the epic and updates main|t_fs_finish_after_merge"
)
