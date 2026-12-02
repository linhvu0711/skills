#!/usr/bin/env bash
# hook: claude PreToolUse Write|Edit|MultiEdit
# hook: codex PreToolUse
# hook: antigravity PreToolUse write.*|.*edit.*|.*replace.*|apply_patch|run_command
# Before a tool call: an edit to an agent doc (SKILL.md, AGENTS.md, CLAUDE.md,
# GEMINI.md, a skill agent) waits until this session has loaded the
# write-for-agents skill. Sessions skipped it on their own.
# Usage: write-for-agents-gate.sh <claude|codex|antigravity>, hook input on stdin.
# FAIL OPEN: any parse error or missing field allows the call. Never use set -e.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
source "$here/lib/harness.sh" 2>/dev/null || exit 0
read_input

doc=""
while IFS= read -r p; do
  case "$p" in
    */SKILL.md|*/AGENTS.md|*/CLAUDE.md|*/GEMINI.md|*/skills/*/agents/*.md|*/.claude/agents/*.md) doc=$p; break ;;
  esac
done < <(written_paths)
[[ -z "$doc" ]] && exit 0

transcript=$(transcript_path)
# A Claude subagent does not see its parent's context, so it checks its own log.
agent_id=$(field .agent_id); session=$(field .session_id)
if [[ $HARNESS == claude && -n "$agent_id" && -n "$session" ]]; then
  sub="$(dirname "$transcript")/$session/subagents/agent-$agent_id.jsonl"
  [[ -f "$sub" ]] && transcript=$sub
fi
[[ -f "$transcript" ]] || exit 0
skill_loaded "$transcript" write-for-agents && exit 0

deny_tool "Before you write or edit $(basename "$doc"), load the write-for-agents skill (or read its SKILL.md if you have no skill tool). Then make this edit again."
exit 0
