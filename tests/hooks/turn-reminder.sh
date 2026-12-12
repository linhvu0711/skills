# turn-reminder.sh: the cases for hooks/turn-reminder.sh, one per harness,
# each fed a turn-start payload. tests/run.sh sources this file after lib.sh
# and runs its cases. The reminder's words are read from turn-reminder.md, so
# a case checks only the shape each harness needs around them.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

# remind <harness> <payload>: run the hook for that harness on the payload,
# in a fresh temp folder T, and hold the reminder's words in text.
remind() {
  T="$(cd "$(mktemp -d)" && pwd -P)"
  printf '%s' "$2" > "$T/payload.json"
  run bash "$here/../../hooks/turn-reminder.sh" "$1" < "$T/payload.json"
  text="$(cat "$here/../../hooks/turn-reminder.md")"
}

t_remind_claude() {
  # Given: a Claude Code turn start
  # When
  remind claude '{"session_id":"s1","hook_event_name":"UserPromptSubmit","prompt":"hi"}'
  # Then
  eq exit 0 "$code"
  eq stdout "$text" "$out"
}

t_remind_codex() {
  # Given: a Codex turn start
  # When
  remind codex '{"session_id":"s1","hook_event_name":"UserPromptSubmit","prompt":"hi"}'
  # Then
  eq exit 0 "$code"
  eq stdout "$(jq -cn --arg t "$text" '{hookSpecificOutput: {hookEventName: "UserPromptSubmit", additionalContext: $t}}')" "$(jq -c . <<<"$out")"
}

t_remind_antigravity() {
  # Given: an Antigravity turn start, its first model call
  # When
  remind antigravity '{"conversationId":"c1","hookEventName":"PreInvocation","invocationNum":0,"lastUserInput":"hi"}'
  # Then
  eq exit 0 "$code"
  eq stdout "$(jq -cn --arg t "$text" '{injectSteps: [{systemMessage: {systemMessage: $t}}]}')" "$(jq -c . <<<"$out")"
}

cases=(
  "turn-reminder prints plain text in claude|t_remind_claude"
  "turn-reminder gives hookSpecificOutput in codex|t_remind_codex"
  "turn-reminder gives injectSteps in antigravity|t_remind_antigravity"
)
