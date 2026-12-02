#!/usr/bin/env bash
# hook: claude UserPromptSubmit
# hook: codex UserPromptSubmit
# hook: antigravity PreInvocation
# At the start of a turn: remind the agent of the plain-style rules for its reply.
# Usage: plain-style.sh <claude|codex|antigravity>, hook input on stdin.
# FAIL OPEN: any parse error prints nothing. Never use set -e.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
source "$here/lib/harness.sh" 2>/dev/null || exit 0
read_input
[[ -z "$(turn_prompt)" ]] && exit 0
add_context "$(cat "$here/plain-style.md" 2>/dev/null)"
exit 0
