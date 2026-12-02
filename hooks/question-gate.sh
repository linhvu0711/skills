#!/usr/bin/env bash
# hook: claude UserPromptSubmit
# hook: codex UserPromptSubmit
# hook: antigravity PreInvocation
# At the start of a turn: when the prompt reads as a question, add a reminder
# to answer and stop. The rule alone was not enough; sessions read questions
# as hidden requests and started editing.
# Usage: question-gate.sh <claude|codex|antigravity>, hook input on stdin.
# FAIL OPEN: any parse error prints nothing. Never use set -e.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
source "$here/lib/harness.sh" 2>/dev/null || exit 0
read_input
prompt=$(turn_prompt)
[[ -z "$prompt" ]] && exit 0

lower=$(printf '%s' "$prompt" | tr '[:upper:]' '[:lower:]' | sed -E 's/^[[:space:]]+//')

# Slash and dollar commands carry their own instructions.
[[ "$lower" == /* || "$lower" == \$* ]] && exit 0

first=${lower%%[[:space:],]*}
case "$first" in
  what|whats|what\'s|why|how|hows|how\'s|should|shall|is|are|isnt|isn\'t|arent|aren\'t|does|do|did|doesnt|doesn\'t|dont|don\'t|can|could|would|will|which|where|when|who|whose|any|was|were|has|have) is_q=1 ;;
esac
[[ "$prompt" == *\?* ]] && is_q=1
[[ -z "$is_q" ]] && exit 0

add_context "This message reads as a question. Take it literally: answer it, then end your turn.
- Read, search, and run commands that change nothing, as needed to answer.
- Change nothing: no edits, writes, installs, commits, or state-changing commands.
- If an action would help, offer it in one line and wait for the user's go.
- If the message also gives a clear order, do that order and answer the question, nothing more."
exit 0
