# extract.sh: the cases for `adapter.py extract` of each harness under the
# core's sessions/ folder. tests/run.sh sources this file after lib.sh and
# runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
A="$here/../../../core/sessions"

# ex_home: fa_home plus, in the Claude s1, a reply, a Bash call, and a
# 400-character result; in the Codex c1 (its path in CX), a reply, an
# exec_command call, and a 400-character result; and one Antigravity chat.
ex_home() {
  fa_home
  local long; long="$(printf 'x%.0s' $(seq 400))"
  local f="$HOME/.claude/projects/-p-app/s1.jsonl"
  jq -nc '{type: "assistant", cwd: "/p/app", timestamp: "2026-10-01T10:01:00Z", message: {role: "assistant", content: [{type: "text", text: "Reading it."}, {type: "tool_use", name: "Bash", input: {command: "cat docs/a.md"}}]}}' >> "$f"
  jq -nc --arg l "$long" '{type: "user", cwd: "/p/app", message: {role: "user", content: [{type: "tool_result", content: $l}]}}' >> "$f"
  CX="$HOME/.codex/sessions/$(date +%Y/%m/%d)/rollout-2026-10-01T10-00-00-c1.jsonl"
  jq -nc '{type: "response_item", payload: {type: "message", role: "assistant", content: [{type: "output_text", text: "Looking."}]}}' >> "$CX"
  jq -nc '{type: "response_item", payload: {type: "function_call", name: "exec_command", arguments: ({cmd: "cat docs/a.md", workdir: "/p/app"} | tojson)}}' >> "$CX"
  jq -nc --arg l "$long" '{type: "response_item", payload: {type: "function_call_output", output: $l}}' >> "$CX"
  agy_chat "$HOME/.gemini/antigravity-cli/conversations/a1.db" /p/app "export the orders" "done" 0
}

t_ex_claude() {
  # Given
  ex_home
  # When
  run python3 "$A/claude/adapter.py" extract "$HOME/.claude/projects/-p-app/s1.jsonl"
  # Then
  eq code 0 "$code"
  has reply "Reading it." "$out"
  has call "→ Bash(cat docs/a.md)" "$out"
  has cut "… [+100 chars truncated]" "$out"
}

t_ex_codex() {
  # Given
  ex_home
  # When
  run python3 "$A/codex/adapter.py" extract "$CX"
  # Then
  eq code 0 "$code"
  has reply "Looking." "$out"
  has call "→ exec_command(cat docs/a.md)" "$out"
  has cut "… [+100 chars truncated]" "$out"
}

t_ex_antigravity() {
  # Given
  ex_home
  # When
  run python3 "$A/antigravity/adapter.py" extract "$HOME/.gemini/antigravity-cli/conversations/a1.db"
  # Then
  eq code 0 "$code"
  has prompt "export the orders" "$out"
  has reply "$(printf '## 🤖 Antigravity\ndone')" "$out"
}

t_ex_summary_after_compact() {
  # Given
  ex_home
  local h p got=""
  # When
  for h in claude codex antigravity; do
    case "$h" in
      claude) p="$HOME/.claude/projects/-p-app/s1.jsonl" ;;
      codex) p="$CX" ;;
      antigravity) p="$HOME/.gemini/antigravity-cli/conversations/a1.db" ;;
    esac
    run python3 "$A/$h/adapter.py" extract "$p" --summary --after-compact
    got+="$h $code $(printf '%s\n' "$out" | grep '^\*\*Render mode' || true) $(printf '%s\n' "$out" | grep -c '^→ ' || true)"$'\n'
  done
  # Then
  eq modes "claude 0 **Render mode:** summary · after last compaction 0
codex 0 **Render mode:** summary 0
antigravity 0 **Render mode:** prompts and replies 0" "${got%$'\n'}"
}

# ex_exec <id> <js>: a Codex rollout in the folder of CX whose one call is
# an exec with this JS input; prints its path.
ex_exec() {
  local f; f="$(dirname "$CX")/rollout-2026-10-01T10-00-00-$1.jsonl"
  jq -nc --arg id "$1" '{type: "session_meta", payload: {id: $id, cwd: "/p/app", timestamp: "2026-10-01T10:00:00Z", source: "cli"}}' > "$f"
  jq -nc '{type: "response_item", payload: {type: "message", role: "user", content: [{type: "input_text", text: "add the flag"}]}}' >> "$f"
  jq -nc --arg js "$2" '{type: "response_item", payload: {type: "custom_tool_call", name: "exec", input: $js}}' >> "$f"
  printf '%s' "$f"
}

t_ex_codex_bare_keys() {
  # Given
  ex_home
  local f; f="$(ex_exec c2 'const a = await tools.exec_command({cmd:"cat docs/a.md",workdir:"/r"}); text(a.output);')"
  # When
  run python3 "$A/codex/adapter.py" extract "$f"
  # Then
  has call "→ exec(exec_command: cat docs/a.md)" "$out"
}

t_ex_codex_every_call() {
  # Given
  ex_home
  local f; f="$(ex_exec c3 'const a = await tools.exec_command({"cmd":"cat docs/a.md"}); const b = await tools.exec_command({"cmd":"head -n 2 docs/b.md"}); text(a.output);')"
  # When
  run python3 "$A/codex/adapter.py" extract "$f"
  # Then
  has calls "→ exec(exec_command: cat docs/a.md; exec_command: head -n 2 docs/b.md)" "$out"
}

t_ex_codex_js_escape() {
  # Given
  ex_home
  local f; f="$(ex_exec c4 'const a = await tools.exec_command({cmd:"printf '"'"'\x41'"'"'"}); text(a.output);')"
  # When
  run python3 "$A/codex/adapter.py" extract "$f"
  # Then
  eq code 0 "$code"
  has call "→ exec(exec_command: printf '\x41')" "$out"
}

t_ex_codex_single_quotes() {
  # Given
  ex_home
  local f; f="$(ex_exec c5 'const a = await tools.exec_command({cmd:'"'"'cat docs/a.md'"'"',workdir:"/r"}); text(a.output);')"
  # When
  run python3 "$A/codex/adapter.py" extract "$f"
  # Then
  has call "→ exec(exec_command: cat docs/a.md)" "$out"
}

cases=(
  "extract prints a Claude session with its call and a result cut at 300 characters|t_ex_claude"
  "extract prints a Codex session with its call and a result cut at 300 characters|t_ex_codex"
  "extract prints an Antigravity chat's prompt and reply|t_ex_antigravity"
  "extract --summary --after-compact keeps each harness to what its log has|t_ex_summary_after_compact"
  "extract prints the command of a Codex exec call whose keys are bare|t_ex_codex_bare_keys"
  "extract prints every call a Codex exec call wraps|t_ex_codex_every_call"
  "extract prints a Codex exec call whose string holds a JavaScript-only escape|t_ex_codex_js_escape"
  "extract prints the command of a Codex exec call whose string is single-quoted|t_ex_codex_single_quotes"
)
