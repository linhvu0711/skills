#!/usr/bin/env bash
# hook: claude Stop timeout=10
# hook: codex Stop timeout=10
# hook: antigravity Stop timeout=10
# At the end of a turn: a session that wrote or edited prose for people (a
# README, a file under docs/) finishes only after it has loaded the unslop
# skill once. Sessions skipped it on their own. Agent docs are
# write-for-agents-gate.sh's job.
# Usage: unslop-gate.sh <claude|codex|antigravity>, hook input on stdin.
# FAIL OPEN: any parse error or missing field allows the stop. Never use set -e.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
source "$here/lib/harness.sh" 2>/dev/null || exit 0
read_input
stop_is_repeat && exit 0

transcript=$(transcript_path)
[[ -f "$transcript" ]] || exit 0
skill_loaded "$transcript" unslop && exit 0

prose=()
while IFS= read -r p; do prose+=("$p"); done < <(prose_files "$transcript")
(( ${#prose[@]} )) || exit 0

block_stop "You changed prose that people read: ${prose[*]}. Load the unslop skill and apply it to the parts you wrote in these files, then finish."
exit 0
