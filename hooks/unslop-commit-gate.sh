#!/usr/bin/env bash
# hook: claude PreToolUse Bash timeout=10
# hook: codex PreToolUse timeout=10
# hook: antigravity PreToolUse run_command timeout=10
# Before a shell command: a `git commit` waits while this session has edited
# prose for people (a README, a file under docs/) and has not loaded unslop,
# so the cleanup lands in the commit, not after the PR. unslop-gate.sh is the
# net for prose that is never committed.
# Files come from the session log, not from git: commands name the checkout
# through shell variables (`git -C "$WT" commit`) a hook cannot resolve.
# Usage: unslop-commit-gate.sh <claude|codex|antigravity>, hook input on stdin.
# FAIL OPEN: any parse error or missing field allows the call. Never use set -e.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
source "$here/lib/harness.sh" 2>/dev/null || exit 0
read_input

cmd=$(shell_command)
grep -qE '(^|[^[:alnum:]_-])git([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+commit([[:space:]]|$)' <<<"$cmd" || exit 0

transcript=$(transcript_path)
[[ -f "$transcript" ]] || exit 0
skill_loaded "$transcript" unslop && exit 0

prose=()
while IFS= read -r p; do prose+=("$p"); done < <(prose_files "$transcript")
(( ${#prose[@]} )) || exit 0

deny_tool "Before this commit: you changed prose that people read: ${prose[*]}. Load the unslop skill and apply it to the parts you wrote in these files, then commit."
exit 0
