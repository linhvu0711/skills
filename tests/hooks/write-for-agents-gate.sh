# write-for-agents-gate.sh: the cases for hooks/write-for-agents-gate.sh on
# the session logs of each harness. tests/run.sh sources this file after lib.sh
# and runs its cases.

# notes_log <harness> [load]: a fresh temp folder T and in it the session log
# `log` of a write to T/notes.txt, and then a write-for-agents load when asked.
notes_log() {
  T="$(cd "$(mktemp -d)" && pwd -P)"
  log="$T/log.jsonl"
  if [ "${2:-}" = load ]; then
    hook_log "$log" "$1" "$T" "$(hook_call "$1" write "$T/notes.txt")" "$(hook_call "$1" load write-for-agents)"
  else
    hook_log "$log" "$1" "$T" "$(hook_call "$1" write "$T/notes.txt")"
  fi
}

# doc_payload <harness> <log>: the payload of a write to T/skills/demo/SKILL.md.
doc_payload() {
  case "$1" in
    claude) jq -cn --arg t "$2" --arg p "$T/skills/demo/SKILL.md" '{session_id: "s1", transcript_path: $t, tool_name: "Write", tool_input: {file_path: $p, content: "x"}}' ;;
    codex) jq -cn --arg t "$2" --arg c "$T" '{session_id: "s1", transcript_path: $t, cwd: $c, tool_name: "apply_patch", tool_input: {command: "*** Begin Patch\n*** Add File: skills/demo/SKILL.md\n+x\n*** End Patch"}}' ;;
    antigravity) jq -cn --arg t "$2" --arg c "$T" '{transcriptPath: $t, cwd: $c, toolCall: {name: "write_to_file", args: {TargetFile: ($c + "/skills/demo/SKILL.md")}}}' ;;
  esac
}

# Given: a log with no write-for-agents load; When: a SKILL.md write
# Then: the gate denies it, naming SKILL.md
doc_without_load() { notes_log "$1"; hook_check write-for-agents-gate "$1" "$(doc_payload "$1" "$log")" deny SKILL.md; }
# Given: a log with the load; When: the same write; Then: it goes through
doc_after_load() { notes_log "$1" load; hook_check write-for-agents-gate "$1" "$(doc_payload "$1" "$log")" ""; }

t_doc_claude_denies() { doc_without_load claude; }
t_doc_codex_denies() { doc_without_load codex; }
t_doc_antigravity_denies() { doc_without_load antigravity; }
t_doc_claude_after_load() { doc_after_load claude; }
t_doc_codex_after_load() { doc_after_load codex; }
t_doc_antigravity_after_load() { doc_after_load antigravity; }

t_doc_claude_subagent_own_log() {
  # Given: the parent log has no load; the subagent's own log, beside it in
  # <session>/subagents/, loaded write-for-agents
  notes_log claude
  mkdir -p "$T/s1/subagents"
  hook_log "$T/s1/subagents/agent-a1.jsonl" claude "$T" "$(hook_call claude load write-for-agents)"
  # When, Then
  hook_check write-for-agents-gate claude "$(doc_payload claude "$log" | jq -c '. + {agent_id: "a1"}')" ""
}

t_doc_codex_path_with_space() {
  # Given: a log with no load; a Codex shell write to a quoted agent file
  # path that holds a space
  notes_log codex
  # When, Then
  hook_check write-for-agents-gate codex "$(jq -cn --arg t "$log" --arg c "$T" '{session_id: "s1", transcript_path: $t, cwd: $c, tool_name: "exec_command", tool_input: {cmd: "cat > \"skills/demo/agents/my agent.md\""}}')" deny "my agent.md"
}

cases=(
  "write-for-agents-gate denies a claude SKILL.md write with no load|t_doc_claude_denies"
  "write-for-agents-gate denies a codex SKILL.md write with no load|t_doc_codex_denies"
  "write-for-agents-gate denies an antigravity SKILL.md write with no load|t_doc_antigravity_denies"
  "write-for-agents-gate lets a claude SKILL.md write through after a load|t_doc_claude_after_load"
  "write-for-agents-gate lets a codex SKILL.md write through after a load|t_doc_codex_after_load"
  "write-for-agents-gate lets an antigravity SKILL.md write through after a load|t_doc_antigravity_after_load"
  "write-for-agents-gate reads a claude subagent's own log|t_doc_claude_subagent_own_log"
  "write-for-agents-gate reads a codex path that holds a space|t_doc_codex_path_with_space"
)
