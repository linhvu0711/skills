# waits.sh: the cases for audit-agent-speed's waits.py.
# tests/run.sh sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
WA="$here/../../../skills/audit-agent-speed/scripts/waits.py"

# wa_at <seconds> [iso]: that many seconds into yesterday's 10:00 UTC, in
# epoch seconds, or as a log line writes it.
wa_at() { python3 -c 'import sys,time; t=int(time.time())//86400*86400-50400+int(sys.argv[1]); print(time.strftime("%Y-%m-%dT%H:%M:%SZ",time.gmtime(t)) if sys.argv[2:] else t)' "$@"; }

# wa_claude <session> <command> <seconds> <calls>: a Claude Code session of
# /p/app whose calls all start at once and each take those seconds.
wa_claude() {
  local f="$HOME/.claude/projects/-p-app/$1.jsonl" i
  claude_chat "$f" /p/app "build it"
  for i in $(seq "$4"); do
    jq -nc --arg id "t$i" --arg c "$2" --arg at "$(wa_at 0 iso)" '{type: "assistant", cwd: "/p/app", timestamp: $at, message: {role: "assistant", content: [{type: "tool_use", id: $id, name: "Bash", input: {command: $c}}]}}' >> "$f"
  done
  for i in $(seq "$4"); do
    jq -nc --arg id "t$i" --arg at "$(wa_at "$3" iso)" '{type: "user", cwd: "/p/app", timestamp: $at, message: {role: "user", content: [{type: "tool_result", tool_use_id: $id, content: "done"}]}}' >> "$f"
  done
}

# wa_codex_call <id> <call id> <start> <end> <js> <output>: one exec call of a
# Codex rollout, and its output.
wa_codex_call() {
  local f; f="$(codex_log "$1")"
  jq -nc --arg id "$2" --arg at "$(wa_at "$3" iso)" --arg js "$5" '{type: "response_item", timestamp: $at, payload: {type: "custom_tool_call", name: "exec", call_id: $id, input: $js}}' >> "$f"
  jq -nc --arg id "$2" --arg at "$(wa_at "$4" iso)" --arg o "$6" '{type: "response_item", timestamp: $at, payload: {type: "custom_tool_call_output", call_id: $id, output: $o}}' >> "$f"
}

t_wa_each_harness() {
  # Given
  temp_folder; export HOME="$T/home"
  wa_claude s1 "pnpm build" 30 1
  codex_chat c1 /p/app "build it"
  wa_codex_call c1 k1 0 10 'const r = await tools.exec_command({cmd:"pnpm build",workdir:"/p/app"}); text(r);' '{"session_id":7,"output":"building"}'
  wa_codex_call c1 k2 15 35 'const r = await tools.write_stdin({session_id:7,chars:"",yield_time_ms:20000}); text(r);' '{"exit_code":0,"output":"done"}'
  agy_chat "$HOME/.gemini/antigravity-cli/conversations/a1.db" /p/app "build it" "done"
  agy_call "$HOME/.gemini/antigravity-cli/conversations/a1.db" run_command '{"CommandLine":"pnpm build"}' "$(wa_at 0)" "$(wa_at 30)"
  # When
  run python3 "$WA" --root /p/app
  # Then
  eq build "0 3 90 30 30" "$code $(jq -r '.commands[] | select(.command == "pnpm build") | [.count, .total_s, .median_s, .slowest_s] | map(round) | join(" ")' <<<"$out")"
}

t_wa_side_by_side_once() {
  # Given
  temp_folder; export HOME="$T/home"
  wa_claude s1 "pnpm build" 30 2
  # When
  run python3 "$WA" --root /p/app
  # Then
  eq waited "0 30" "$code $(jq -r '.waited_s | round' <<<"$out")"
}

cases=(
  "waits: each harness|t_wa_each_harness"
  "waits: side by side once|t_wa_side_by_side_once"
)
