# lib.sh: the helpers every test case shares, the one fake gh, the fake
# curl, and the fake nsc. tests/run.sh sources this file first, then each
# test file, so the cases there call these helpers by name.

# Run from a git hook or `git rebase --exec`, git sets GIT_DIR and its kin,
# and every temp repo below would write into the caller's repo instead.
while IFS= read -r v; do unset "$v"; done < <(git rev-parse --local-env-vars)

# fake_home: a fresh HOME for the case, which link.sh, adopt.sh, and every
# harness path follow, so a commit or checkout with the hooks on writes there
# and never into the real home. The runner calls it for each case, since cases
# run at the same time. The one T3 folder keeps link.sh's no-folder line quiet.
# T3CODE_HOME and T3CODE_CLI_PATH, set inside T3 Code, would name the real T3.
fake_home() {
  HOME="$(mktemp -d)"; mkdir -p "$HOME/.t3/userdata/providers/antigravity/p1"; export HOME
  unset T3CODE_HOME T3CODE_CLI_PATH
}

# The repo's scripts/ folder, which repo copies into each case's repo. A
# sourced test file sets its own `here`.
scripts_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../scripts" && pwd -P)"
# The tests/ folder, which holds the test tier file in fixtures/.
tests_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

# temp_folder: a new empty temp folder T, its path with no link in it.
temp_folder() { T="$(cd "$(mktemp -d)" && pwd -P)"; }

# repo: a fresh repo in a temp folder with scripts/; all of core/, which its
# scripts run, kept out of git so check.sh reads none of its links to docs/;
# the test tier file as core/subagents/model-tiers.md, the one core file git
# holds; and rules/shared.md, which check.sh needs and link.sh writes the
# harness rules files from, committed; cd into it. A case that commits a core
# file of its own adds it with `git add -f`.
# Sets T (the temp folder) and R (the repo, a physical path).
repo() {
  temp_folder; R="$T/repo"
  mkdir -p "$R"; cd "$R"
  git init -q
  git config user.email t@example.invalid; git config user.name t
  git config commit.gpgsign false; git config core.hooksPath .no-hooks
  cp -R "$scripts_dir" "$R/scripts"
  cp -R "$scripts_dir/../core" "$R/core"; printf '/core/\n' >> .git/info/exclude
  cp "$tests_dir/fixtures/model-tiers.md" "$R/core/subagents/model-tiers.md"
  mkdir -p "$R/rules"; printf 'Rule one.\n' > "$R/rules/shared.md"
  git add scripts rules; git add -f core/subagents/model-tiers.md; git commit -qm init
}

# run <cmd...>: run it, keep its exit code in `code`, stdout in `out`, stderr in `err`.
run() {
  code=0
  "$@" >"$T/out" 2>"$T/err" || code=$?
  out="$(cat "$T/out")"; err="$(cat "$T/err")"
}

# last_err: the last line of the run's stderr, where a stop says why.
last_err() { printf '%s\n' "$err" | tail -n 1; }

eq() { [ "$2" = "$3" ] || { printf '%s: expected [%s], got [%s]\n' "$1" "$2" "$3" >&2; exit 1; }; }
has() { case "$3" in *"$2"*) ;; *) printf '%s: [%s] not in [%s]\n' "$1" "$2" "$3" >&2; exit 1 ;; esac; }
lacks() { case "$3" in *"$2"*) printf '%s: [%s] in [%s]\n' "$1" "$2" "$3" >&2; exit 1 ;; esac; }

# tier_row <key> [<row>]: the row of core/subagents/model-tiers.md whose first
# cell is <key> replaced by <row>, its `\t` read as tabs, or taken out with no
# <row>.
tier_row() {
  local f=core/subagents/model-tiers.md
  awk -F '\t' -v k="$1" -v l="$(printf '%b' "${2:-}")" -v cut="$(($# < 2))" '$1 == k { if (!cut) print l; next } { print }' "$f" > "$f.new"
  mv "$f.new" "$f"
}

# full_agent: the frontmatter lines of a skill agent `helper` with every field.
full_agent='name: helper
description: Reviews one "demo" diff.
tools: Read, Grep, Glob, Bash
tier: 1
checker: no'

# agent <skill> <name>: a skill agent file skills/<skill>/agents/<name>.md,
# full_agent under that name, with a two-line body.
agent() {
  mkdir -p "skills/$1/agents"
  printf -- '---\n%s\n---\nReview the diff.\nMatch \\d+ in "x".\n' "${full_agent/name: helper/name: $2}" > "skills/$1/agents/$2.md"
}

# fake_gh: a fake gh and a no-op sleep first on PATH, in the temp folder T
# (made when T is not set yet). The gh answers from fixture files in
# $FAKE_GH, by route: `pr list` is pr-list, `pr view` pr-view, `issue list`
# issue-list, `issue close` issue-close, `issue edit` issue-edit, `issue comment` issue-comment, `label create` label-create, `label list` label-list, `run list` run-list, `repo view` repo-view, `api graphql` graphql, `api user` user, `auth token` auth-token,
# `api repos/…/rules/branches/…` rules, `api repos/…/branches/…` branch,
# `api repos/…/actions/jobs/…` job, `api repos/…/attempts/…/jobs` attempt-jobs,
# `api repos/…/actions/runs?…` runs,
# `api repos/…/actions/workflows` workflows,
# `api repos/…/actions/workflows/…/runs` workflow-runs,
# `api repos/…/actions/runs/…/jobs` run-jobs, `api repos/…/stacks…` stacks,
# `api repos/…/commits?…` commits,
# `api repos/…/commits/<sha>/pulls` commit-pulls,
# `api repos/…/contents/…?ref=<ref>` contents, any other `api repos/…` repo, `pr merge`
# pr-merge, and `pr comment` pr-comment. Each
# route counts its calls in <route>.calls and logs their args in
# <route>.args, one line per call (a newline inside an arg becomes a space).
# `api graphql … -F r=<r>` prints graphql.<r>.fail to stderr and fails, or
# prints graphql.<r>.json, when one exists, so each repo can answer its own.
# Call n of a route prints <route>.<n>.fail or <route>.fail to stderr and
# fails when one exists. A failing call also prints <route>.<n>.body or
# <route>.body on stdout when one exists, as gh api prints its error body. Else it prints <route>.stderr to stderr when one
# exists, as gh prints a hint beside its answer, and
# `pr list … --base <b>` or `--head <b>` prints pr-list.<b, with / as _>.json,
# or `[]` when there is none, contents prints contents.<ref>.json, so each
# commit can hold its own file, workflow-runs prints
# workflow-runs.<workflow id>.json, 100 runs a page, run-jobs prints run-jobs.run-<run id>.json
# when there is one, commit-pulls prints commit-pulls.<sha>.json,
# or `[]` when there is none, and every other route prints <route>.<n>.json or
# <route>.json. The answer goes through `jq -r` when given -q or --jq.
# Call n of a route whose <route>.<n>.hold or <route>.hold is a named pipe
# reads one line from it first, after the call is logged, so a race case
# holds that call open while another command runs.
# It also points the Label store at $T/labels.json and fixes its day, so
# every case has its own store and a clock that does not move.
fake_gh() {
  [ -n "${T:-}" ] || temp_folder
  mkdir -p "$T/bin" "$T/gh"
  cat > "$T/bin/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
q=""; args=""; branch=""
while [ $# -gt 0 ]; do
  case "$1" in
    -q|--jq) q="$2"; shift 2 ;;
    --base|--head) branch="${2:-}"; args="$args $1 $branch"; shift 2 ;;
    *) args="$args ${1//$'\n'/ }"; shift ;;
  esac
done
case "$args" in
  " pr list"*) key=pr-list ;;
  " pr view"*) key=pr-view ;;
  " issue list"*) key=issue-list ;;
  " issue view"*) key=issue-view ;;
  " issue close"*) key=issue-close ;;
  " issue edit"*) key=issue-edit ;;
  " issue comment"*) key=issue-comment ;;
  " label create"*) key=label-create ;;
  " label list"*) key=label-list ;;
  " run list"*) key=run-list ;;
  " repo view"*) key=repo-view ;;
  " api graphql"*) key=graphql ;;
  " api user"*) key=user ;;
  " api repos/"*/stacks*) key=stacks ;;
  " auth token"*) key=auth-token ;;
  " api repos/"*/rules/branches/*) key=rules ;;
  " api repos/"*/branches/*) key=branch ;;
  " api repos/"*/actions/jobs/*) key=job ;;
  " api repos/"*/attempts/*/jobs*) key=attempt-jobs ;;
  " api repos/"*/actions/runs/*/jobs*) key=run-jobs ;;
  " api repos/"*/actions/runs\?*) key=runs ;;
  " api repos/"*/actions/workflows/*/runs*) key=workflow-runs ;;
  " api repos/"*/actions/workflows*) key=workflows ;;
  " api repos/"*/issues/*/comments*) key=issue-comments ;;
  " api repos/"*/issues/*/reactions*) key=reactions ;;
  " api repos/"*/pulls/*/reviews*) key=reviews ;;
  " api repos/"*/commits/*/pulls*) key=commit-pulls ;;
  " api repos/"*/commits\?*) key=commits ;;
  " api repos/"*/contents/*\?ref=*) key=contents ;;
  " api repos/"*) key=repo ;;
  " pr merge"*) key=pr-merge ;;
  " pr comment"*) key=pr-comment ;;
  *) printf 'fake gh: no route for%s\n' "$args" >&2; exit 2 ;;
esac
n=$(( $(cat "$FAKE_GH/$key.calls" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$FAKE_GH/$key.calls"
printf '%s\n' "${args# }" >> "$FAKE_GH/$key.args"
for h in "$FAKE_GH/$key.$n.hold" "$FAKE_GH/$key.hold"; do
  if [ -p "$h" ]; then read -r _ <"$h"; break; fi
done
if [ "$key" = graphql ] && [[ "$args" =~ \ -F\ r=([^ ]+) ]]; then
  r="${BASH_REMATCH[1]}"
  if [ -f "$FAKE_GH/graphql.$r.fail" ]; then cat "$FAKE_GH/graphql.$r.fail" >&2; exit 1; fi
  if [ -f "$FAKE_GH/graphql.$r.json" ]; then
    if [ -n "$q" ]; then jq -r "$q" "$FAKE_GH/graphql.$r.json"; else cat "$FAKE_GH/graphql.$r.json"; fi
    exit 0
  fi
fi
for f in "$FAKE_GH/$key.$n.fail" "$FAKE_GH/$key.fail"; do
  if [ -f "$f" ]; then
    for b in "$FAKE_GH/$key.$n.body" "$FAKE_GH/$key.body"; do
      if [ -f "$b" ]; then cat "$b"; break; fi
    done
    cat "$f" >&2; exit 1
  fi
done
if [ -f "$FAKE_GH/$key.stderr" ]; then cat "$FAKE_GH/$key.stderr" >&2; fi
if [ "$key" = pr-list ]; then
  f="$FAKE_GH/pr-list.$(printf '%s' "$branch" | tr / _).json"
  if [ -f "$f" ]; then answer="$(cat "$f")"; else answer='[]'; fi
elif [ "$key" = commit-pulls ]; then
  [[ "$args" =~ /commits/([^/ ]+)/pulls ]]
  f="$FAKE_GH/commit-pulls.${BASH_REMATCH[1]}.json"
  if [ -f "$f" ]; then answer="$(cat "$f")"; else answer='[]'; fi
elif [ "$key" = workflow-runs ]; then
  [[ "$args" =~ /workflows/([^/ ]+)/runs ]]
  f="$FAKE_GH/workflow-runs.${BASH_REMATCH[1]}.json"
  page=1; if [[ "$args" =~ [?\&]page=([0-9]+) ]]; then page="${BASH_REMATCH[1]}"; fi
  answer="$(jq --argjson p "$page" '.workflow_runs |= .[($p - 1) * 100 : $p * 100]' "$f")"
elif [ "$key" = run-jobs ] && [[ "$args" =~ /runs/([^/ ]+)/jobs ]] && [ -f "$FAKE_GH/run-jobs.run-${BASH_REMATCH[1]}.json" ]; then
  answer="$(cat "$FAKE_GH/run-jobs.run-${BASH_REMATCH[1]}.json")"
elif [ "$key" = contents ]; then
  [[ "$args" =~ [?\&]ref=([^ \&]+) ]]
  answer="$(cat "$FAKE_GH/contents.${BASH_REMATCH[1]}.json")"
else
  f="$FAKE_GH/$key.$n.json"; [ -f "$f" ] || f="$FAKE_GH/$key.json"
  answer="$(cat "$f")"
fi
if [ -n "$q" ]; then jq -r "$q" <<<"$answer"; else printf '%s\n' "$answer"; fi
EOF
  printf '#!/usr/bin/env bash\nexit 0\n' > "$T/bin/sleep"
  chmod +x "$T/bin/gh" "$T/bin/sleep"
  export PATH="$T/bin:$PATH" FAKE_GH="$T/gh"
  export GH_LABEL_STORE="$T/labels.json" GH_LABEL_STORE_TODAY=2026-12-14
}

# fake_labels <owner/repo> <n> [<name>...]: issue <n>'s labels in the Label
# store fake_gh points at, set by label_store.py. GitHub's open issues are
# `[]` unless repo.json is there, so a repo's first set imports nothing.
fake_labels() {
  [ -f "$FAKE_GH/repo.json" ] || echo '[]' > "$FAKE_GH/repo.json"
  python3 "$tests_dir/../core/github/label_store.py" set "$@" >/dev/null
}

# fake_curl: a fake curl first on PATH, in the temp folder T (made when T is
# not set yet). cd into T.
# The curl answers from fixture files in $FAKE_CURL, by route: the method and
# the URL's path, query dropped, every / as _, as in
# POST_v3_organizations_org1_sessions. It logs `<METHOD> <path>` to calls,
# writes -d to <route>.data, writes <route>.json to the -o file, or to stdout
# when there is no -o, and with -w prints the format with %{http_code} filled
# in from <route>.code, or 200, as real curl does. A route with no fixture
# answers 404; a <route>.exit
# fixture makes the call exit with that code instead. A call whose query has
# after=<c> answers <route>.after-<c>.json when there is one, so a test can
# serve each page of a paged answer.
fake_curl() {
  [ -n "${T:-}" ] || temp_folder
  mkdir -p "$T/bin" "$T/curl"
  cat > "$T/bin/curl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
out=""; method=GET; data=""; url=""; w=""
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out="$2"; shift 2 ;;
    -X) method="$2"; shift 2 ;;
    -d) data="$2"; shift 2 ;;
    -w) w="$2"; shift 2 ;;
    -H|-F) shift 2 ;;
    -*) shift ;;
    *) url="$1"; shift ;;
  esac
done
path="/${url#*://*/}"; path="${path%%\?*}"
key="$method$(printf '%s' "$path" | tr / _)"
after=""; case "$url" in *"?after="*|*"&after="*) after="${url##*after=}"; after="${after%%&*}" ;; esac
printf '%s %s\n' "$method" "$path" >> "$FAKE_CURL/calls"
[ -z "$data" ] || printf '%s\n' "$data" > "$FAKE_CURL/$key.data"
# A <key>.exit file makes the call fail with that curl exit code, as a
# timeout (28) does.
[ ! -f "$FAKE_CURL/$key.exit" ] || exit "$(cat "$FAKE_CURL/$key.exit")"
page="$FAKE_CURL/$key.json"
[ -z "$after" ] || [ ! -f "$FAKE_CURL/$key.after-$after.json" ] || page="$FAKE_CURL/$key.after-$after.json"
if [ -f "$page" ]; then
  cat "$page" > "${out:-/dev/stdout}"
  code="$(cat "$FAKE_CURL/$key.code" 2>/dev/null || printf 200)"
else
  printf '{"detail":"fake curl: no fixture %s"}\n' "$key" > "${out:-/dev/stdout}"
  code=404
fi
[ -z "$w" ] || printf '%b' "${w//'%{http_code}'/$code}"
EOF
  chmod +x "$T/bin/curl"
  export PATH="$T/bin:$PATH" FAKE_CURL="$T/curl"
  cd "$T"
}

# fake_nsc: a fake nsc first on PATH, beside the fake gh. Call n logs its
# args to $FAKE_NSC/calls and its stdin to $FAKE_NSC/stdin.<n>; `create`
# writes mac-1 to its --cidfile; a call prints $FAKE_NSC/<n>.out and exits
# with $FAKE_NSC/<n>.exit when those files exist.
fake_nsc() {
  fake_gh
  mkdir -p "$T/nsc"
  cat > "$T/bin/nsc" <<'EOF'
#!/usr/bin/env bash
n=$(( $(cat "$FAKE_NSC/n" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$FAKE_NSC/n"
printf '%s\n' "$*" >> "$FAKE_NSC/calls"
cat > "$FAKE_NSC/stdin.$n"
if [ "$1" = create ]; then
  while [ $# -gt 0 ]; do [ "$1" = --cidfile ] && echo mac-1 > "$2"; shift; done
fi
[ ! -f "$FAKE_NSC/$n.out" ] || cat "$FAKE_NSC/$n.out"
[ ! -f "$FAKE_NSC/$n.exit" ] || exit "$(cat "$FAKE_NSC/$n.exit")"
exit 0
EOF
  chmod +x "$T/bin/nsc"
  export FAKE_NSC="$T/nsc"
  printf 'gho_secret\n' > "$FAKE_GH/auth-token.json"
}

# agy_python <word>...: run the Python on stdin with these words, after
# varint and field, which write the protobuf an Antigravity chat holds.
agy_python() {
  { cat <<'EOF'
def varint(n):
    out = b""
    while True:
        b = n & 0x7F; n >>= 7
        out += bytes([b | (0x80 if n else 0)])
        if not n:
            return out

def field(num, value):
    if isinstance(value, int):
        return varint(num << 3) + varint(value)
    data = value.encode() if isinstance(value, str) else value
    return varint(num << 3 | 2) + varint(len(data)) + data
EOF
    cat
  } | python3 -I - "$@"
}

# agy_chat <file> <cwd> <prompt> <reply> [<days ago>] [<title>]: an Antigravity
# chat file, in the shape agy 1.5.12 writes: SQLite with protobuf blobs, its
# id the file's stem, one prompt and one reply <days ago> days back (default
# 0). <cwd> is one path or several joined by `,`. An empty prompt writes a chat
# with no steps. A title also goes in conversation_summaries.db beside the
# conversations folder. Shared, since the session adapter's tests and recall's
# both build chats.
agy_chat() {
  mkdir -p "$(dirname "$1")"
  agy_python "$@" <<'EOF'
import os, sqlite3, sys, time

path, cwd, prompt, reply = sys.argv[1:5]
days = int(sys.argv[5]) if len(sys.argv) > 5 and sys.argv[5] else 0
title = sys.argv[6] if len(sys.argv) > 6 else ""
cid = os.path.splitext(os.path.basename(path))[0]
when = field(1, field(1, int(time.time()) - days * 86400))
spaces = b"".join(field(12, "file://" + p) for p in cwd.split(","))
db = sqlite3.connect(path)
db.execute("create table trajectory_meta (trajectory_id text, cascade_id text)")
db.execute("create table steps (idx integer, step_type integer, metadata blob, step_payload blob)")
db.execute("insert into trajectory_meta values ('t-' || ?, ?)", (cid, cid))
if prompt:
    ask = field(1, 14) + field(19, field(2, prompt) + field(12, spaces))
    answer = field(1, 15) + field(20, field(1, reply))
    db.execute("insert into steps values (0, 14, ?, ?)", (when, ask))
    db.execute("insert into steps values (1, 15, ?, ?)", (when, answer))
db.commit()
if title:
    summary = sqlite3.connect(os.path.join(os.path.dirname(path), "..", "conversation_summaries.db"))
    summary.execute("create table if not exists conversation_summaries (conversation_id text, title text)")
    summary.execute("insert into conversation_summaries values (?, ?)", (cid, title))
    summary.commit()
EOF
}

# hook_call <harness> write <path> | hook_call <harness> load <skill>: one
# session-log line in that harness's shape, in which the session writes the
# file with its file tool or loads the skill. Shared, since the tests of
# each gate hook build session logs.
hook_call() {
  case "$1:$2" in
    claude:write) jq -cn --arg p "$3" '{type: "assistant", message: {content: [{type: "tool_use", name: "Write", input: {file_path: $p, content: "new"}}]}}' ;;
    claude:load) jq -cn --arg s "$3" '{type: "assistant", message: {content: [{type: "tool_use", name: "Skill", input: {skill: $s}}]}}' ;;
    codex:write) jq -cn --arg p "$3" '{type: "response_item", payload: {type: "custom_tool_call", name: "apply_patch", input: ("*** Begin Patch\n*** Add File: " + $p + "\n+new\n*** End Patch")}}' ;;
    codex:load) jq -cn --arg c "cat /skills/$3/SKILL.md" '{type: "response_item", payload: {type: "function_call", name: "exec_command", arguments: ({cmd: $c} | tojson)}}' ;;
    antigravity:write) jq -cn --arg p "$3" '{type: "PLANNER_RESPONSE", tool_calls: [{name: "write_to_file", args: {TargetFile: $p}}]}' ;;
    antigravity:load) jq -cn --arg p "/skills/$3/SKILL.md" '{type: "PLANNER_RESPONSE", tool_calls: [{name: "view_file", args: {AbsolutePath: $p}}]}' ;;
  esac
}

# hook_log <file> <harness> <cwd> <line>...: a session log of those lines. A
# Codex log opens with its session_meta, which names the cwd its relative
# paths start from.
hook_log() {
  local f="$1" h="$2" cwd="$3"
  shift 3
  : > "$f"
  [ "$h" != codex ] || jq -cn --arg c "$cwd" '{type: "session_meta", payload: {cwd: $c}}' >> "$f"
  printf '%s\n' "$@" >> "$f"
}

# hook_check <gate> <harness> <payload> <decision> [<text>]: run
# hooks/<gate>.sh for that harness with the payload on stdin and TMPDIR T,
# then check it exits 0 with that decision: block, continue, or deny, or ""
# when it prints nothing and lets the call through; and, when given, that the
# text is in its output.
hook_check() {
  printf '%s' "$3" > "$T/payload.json"
  run env TMPDIR="$T" bash "$scripts_dir/../hooks/$1.sh" "$2" < "$T/payload.json"
  eq exit 0 "$code"
  eq decision "$4" "$(jq -r '.decision // .hookSpecificOutput.permissionDecision // empty' <<<"$out")"
  [ -n "$4" ] || eq stdout "" "$out"
  [ -z "${5:-}" ] || has stdout "$5" "$out"
}

# agy_call <db> <tool> <json args> [<start> <end>]: one more step in an
# agy_chat chat, of type 132, a tool call: the tool name at payload field 5,
# then 4, then 2, and its JSON args at 5, then 4, then 3, as agy 1.5.12 stores
# them. A start and an end, in epoch seconds, go in metadata fields 6 and 8.
agy_call() {
  agy_python "$@" <<'PY'
import sqlite3, sys

path, tool, args = sys.argv[1:4]
when = b"".join(field(num, field(1, int(at))) for num, at in zip((6, 8), sys.argv[4:]))
db = sqlite3.connect(path)
idx = db.execute("select coalesce(max(idx), -1) + 1 from steps").fetchone()[0]
db.execute("insert into steps values (?, 132, ?, ?)", (idx, when, field(5, field(4, field(2, tool) + field(3, args)))))
db.commit()
PY
}

# days_ago <n>: the local date n days back, YYYY-MM-DD.
days_ago() { python3 -c 'import datetime as d,sys; print(d.date.today()-d.timedelta(days=int(sys.argv[1])))' "$1"; }

# aged <file> <days ago>: set the file's last change that many days back.
aged() { python3 -c 'import os,sys,time; t=time.time()-int(sys.argv[2])*86400; os.utime(sys.argv[1],(t,t))' "$1" "$2"; }

# claude_chat <file> <cwd> <prompt> [<days ago>]: a Claude Code session log
# with one prompt, its id the file's stem, last changed <days ago> days back
# (default 0).
claude_chat() {
  mkdir -p "$(dirname "$1")"
  jq -nc --arg id "$(basename "$1" .jsonl)" --arg cwd "$2" --arg p "$3" '{type: "user", message: {role: "user", content: $p}, timestamp: "2026-10-01T10:00:00Z", cwd: $cwd, sessionId: $id}' > "$1"
  aged "$1" "${4:-0}"
}

# codex_log <id> [<days ago>]: the path of a Codex rollout that started <days
# ago> days back (default 0).
codex_log() {
  local day; day="$(days_ago "${2:-0}")"
  printf '%s' "$HOME/.codex/sessions/${day//-//}/rollout-${day}T10-00-00-$1.jsonl"
}

# codex_chat <id> <cwd> <prompt> [<days ago>]: a Codex rollout at codex_log's
# path with one prompt, last changed the day it started.
codex_chat() {
  local f; f="$(codex_log "$1" "${4:-0}")"; mkdir -p "$(dirname "$f")"
  jq -nc --arg id "$1" --arg cwd "$2" '{type: "session_meta", payload: {id: $id, cwd: $cwd, timestamp: "2026-10-01T10:00:00Z", source: "cli"}}' > "$f"
  jq -nc --arg p "$3" '{type: "response_item", payload: {type: "message", role: "user", content: [{type: "input_text", text: $p}]}}' >> "$f"
  aged "$f" "${4:-0}"
}

# fa_home: a fresh HOME with one Claude session and one Codex rollout of
# /p/app, both changed today, and no Antigravity folder. The find-all and
# extract tests both build one.
fa_home() {
  temp_folder; export HOME="$T/home"
  claude_chat "$HOME/.claude/projects/-p-app/s1.jsonl" /p/app "fix the export"
  codex_chat c1 /p/app "add the flag"
}

# fa_fake <find source>: a copy of the sessions folder at $T/core/sessions,
# beside the shared git files the scripts that read it also use, with one more harness, `fake`, whose adapter defines `find(scope, query)` with
# this source. The find-all and read-count tests both build one.
fa_fake() {
  mkdir -p "$T/core"; cp -R "$tests_dir/../core/sessions" "$tests_dir/../core/git" "$tests_dir/../core/die.sh" "$T/core/"; mkdir -p "$T/core/sessions/fake"
  {
    cat <<'EOF'
import os, sys, time
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(here))
import adapter_lib as lib
EOF
    printf '%s\n' "$1"
    printf '%s\n' 'HARNESS = lib.Harness(name="fake", label="Fake", data=[here], find=find, extract=lambda path, options: "", uses=lambda path: lib.Uses([], [], set()), waits=lambda path: [], spend=lambda path: None, skill_dirs=[])'
  } > "$T/core/sessions/fake/adapter.py"
}
