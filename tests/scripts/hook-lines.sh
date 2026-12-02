# hook-lines.sh: the cases for scripts/hook-lines.sh. tests/run.sh sources
# this file after lib.sh and runs its cases.

t_hook_lines_lists_match_and_timeout() {
  # Given: two hook lines in the top block, and one after it
  T="$(cd "$(mktemp -d)" && pwd -P)"
  printf '%s\n' '#!/usr/bin/env bash' '# hook: claude PreToolUse Bash timeout=10' '# hook: codex Stop' 'exit 0' '# hook: claude Stop' > "$T/hook.sh"
  # When
  run bash "$scripts_dir/hook-lines.sh" list < "$T/hook.sh"
  # Then
  eq exit 0 "$code"
  eq stdout "$(printf 'claude\tPreToolUse\tBash\t10\ncodex\tStop\t\t5')" "$out"
}

cases=(
  "reader lists each hook line with its match and time limit|t_hook_lines_lists_match_and_timeout"
)
