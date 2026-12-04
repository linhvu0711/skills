#!/usr/bin/env bash
# hook: claude UserPromptSubmit
# hook: codex UserPromptSubmit
# hook: antigravity PreInvocation
# At the start of a turn: remind the agent of the question rule and the
# writing rules. The rules file loads once per chat, so a long chat drifts
# from it.
# Usage: turn-reminder.sh <claude|codex|antigravity>, hook input on stdin.
# FAIL OPEN: any parse error prints nothing. Never use set -e.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
source "$here/lib/harness.sh" 2>/dev/null || exit 0
read_input
[[ -z "$(turn_prompt)" ]] && exit 0
add_context "$(cat "$here/turn-reminder.md" 2>/dev/null)"
exit 0
