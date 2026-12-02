#!/usr/bin/env bash
# hook: antigravity SessionStart
# At the start of an Antigravity chat: add the shared rules to its context.
# T3 does not load ~/.gemini/GEMINI.md for Antigravity chats; remove this gate
# once it does (https://github.com/pingdotgg/t3code/pull/29197 was closed unmerged).
# The agy CLI does load GEMINI.md; the rules then come twice, which is harmless.
# FAIL OPEN: any error prints nothing. Never use set -e.

rules="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../rules/shared.md"
[[ -f "$rules" ]] || exit 0
jq -n --rawfile r "$rules" '{injectSteps: [{systemMessage: {systemMessage:
  ("The user'"'"'s rules for every chat on this Mac follow. Follow them.\n\n" + $r)}}]}' 2>/dev/null
exit 0
