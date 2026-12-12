# mac-setup.sh: the cases for build-in-cloud's Mac setup script, run on the
# local machine with the fake curl of lib.sh. tests/run.sh sources this file
# after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
SETUP="$here/../../../skills/build-in-cloud/scripts/mac-setup.sh"

wid=0f0e0d0c-0b0a-4908-8706-050403020100
state_json='{"version":1,"workerIdsByDisplayName":{"ho-1":"0f0e0d0c-0b0a-4908-8706-050403020100"}}'

# setup_mac: a bare repo at $T/o/r.git, its branch in base; the fake curl,
# which answers the CLI install with a no-op and /readyz with 200; a fake
# agent that exits 0; and ~/.ho-env, which the worker's shell sources just
# before the agent starts, so it copies the state file the worker starts
# with to $T/seen, or writes none there.
setup_mac() {
  repo
  git clone -q --bare "$R" "$T/o/r.git"
  base="$(git -C "$R" branch --show-current)"
  fake_curl
  printf ':\n' > "$FAKE_CURL/GET_install.json"
  printf '{}\n' > "$FAKE_CURL/GET_readyz.json"
  mkdir -p "$HOME/.local/bin"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$HOME/.local/bin/agent"
  chmod +x "$HOME/.local/bin/agent"
  { printf 'export GH_TOKEN=t\n'
    printf 'cp ~/.cursor/agent-cli-state.json %q 2>/dev/null || echo none > %q\n' "$T/seen" "$T/seen"
  } > "$HOME/.ho-env"
}

t_mac_setup_writes_id_before_start() {
  # Given
  setup_mac
  # When
  run bash "$SETUP" ho-1 "$T/o/r" "$base" 127.0.0.1:47199 "$wid"
  # Then
  eq "state the worker starts with" "$state_json" "$(cat "$T/seen")"
}

t_mac_setup_waits_for_id() {
  # Given: no worker ID given; the ID lands in the state file only after
  # /readyz already answers, as Cursor saves it (71d76bcf), here on the
  # first wait
  setup_mac
  printf '%s\n' "$state_json" > "$T/state.json"
  printf '#!/usr/bin/env bash\nmkdir -p "$HOME/.cursor"\ncp %q "$HOME/.cursor/agent-cli-state.json"\n' "$T/state.json" > "$T/bin/sleep"
  chmod +x "$T/bin/sleep"
  # When
  run bash "$SETUP" ho-1 "$T/o/r" "$base" 127.0.0.1:47199
  # Then
  eq exit 0 "$code"
  eq stdout "$wid" "$out"
}

cases=(
  "mac setup writes the worker ID before the worker starts|t_mac_setup_writes_id_before_start"
  "mac setup waits for the worker ID after the worker is ready|t_mac_setup_waits_for_id"
)
