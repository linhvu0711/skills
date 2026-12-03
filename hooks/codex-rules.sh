#!/usr/bin/env bash
# hook: codex SessionStart
# At the start of a Codex chat: rebuild ~/.codex/AGENTS.md from rules/, since
# Codex cannot include a file, so an edit not committed yet reaches it.
# Codex adds a SessionStart hook's stdout to the chat, so it prints nothing.
# FAIL OPEN: a failed rebuild leaves the old copy. Never use set -e,
# see docs/adr/0066-hooks-fail-open.md

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
bash "$here/../scripts/link.sh" --codex-rules >/dev/null 2>&1
exit 0
