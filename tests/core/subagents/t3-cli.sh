# t3-cli.sh: the cases for the core's t3-cli.sh, the T3 lookup that
# orchestrate.sh and run-in-t3 both run. tests/run.sh sources this file after
# lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

C="$here/../../../core/subagents/t3-cli.sh"

# t3_setup: a temp folder T with an executable file $T/t3.
t3_setup() {
  T="$(cd "$(mktemp -d)" && pwd -P)"
  printf '#!/bin/sh\n' > "$T/t3"; chmod +x "$T/t3"
}

t_t3_path() {
  # Given: an executable t3
  t3_setup
  # When
  run env T3CODE_CLI_PATH="$T/t3" bash "$C"
  # Then
  eq exit 0 "$code"
  eq stdout "$T/t3" "$out"
}

# t3_home_setup: a temp T3CODE_HOME at T whose service-state.json names
# version 9.9.9 as the running one, with no t3 for it yet.
t3_home_setup() {
  t3_setup
  mkdir -p "$T/runtime/versions/9.9.9"
  printf '{"activeVersion":"9.9.9"}\n' > "$T/runtime/service-state.json"
}

t_t3_home() {
  # Given: T3CODE_HOME names 9.9.9 as running, and its t3 is executable
  t3_home_setup
  printf '#!/bin/sh\n' > "$T/runtime/versions/9.9.9/t3"; chmod +x "$T/runtime/versions/9.9.9/t3"
  # When
  run env -u T3CODE_CLI_PATH T3CODE_HOME="$T" bash "$C"
  # Then
  eq exit 0 "$code"
  eq stdout "$T/runtime/versions/9.9.9/t3" "$out"
}

t_t3_home_no_t3() {
  # Given: T3CODE_HOME names 9.9.9 as running, and it has no t3
  t3_home_setup
  # When
  run env -u T3CODE_CLI_PATH T3CODE_HOME="$T" bash "$C"
  # Then
  eq exit 1 "$code"
}

cases=(
  "it prints the t3 that T3CODE_CLI_PATH names|t_t3_path"
  "it finds the running t3 under T3CODE_HOME when T3CODE_CLI_PATH is unset|t_t3_home"
  "it stops when the active version has no t3|t_t3_home_no_t3"
)
