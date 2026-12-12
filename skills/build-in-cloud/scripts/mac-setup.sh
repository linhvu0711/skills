#!/usr/bin/env bash
# The setup of a rented Mac, run on the Mac. mac.sh sends this file over ssh as
#   bash -s -- <worker> <repo-url> <base> <mgmt-addr> [<worker-id>]
# after it put the keys in ~/.ho-env. It installs the Cursor CLI, writes the
# worker ID into Cursor's state file when one is given, clones the repo at
# <base>, starts the worker, waits until its /readyz answers and its ID is in
# the state file, and prints that ID. A worker with no ID after 45 tries: the
# last lines of its log on stderr, exit 1.
# The Mac has no core file and may have no jq, and its bash may be 3.2: the
# script reads and writes its JSON with printf and grep, stops with its own
# lines, and keeps to bash 3.2. The body is one function, called on the last
# line, so bash reads it all from stdin before a step runs.
set -euo pipefail

main() {
  local worker="$1" repo="$2" base="$3" addr="$4" wid="${5:-}" name i w
  name="${repo##*/}"
  curl -fsS https://cursor.com/install | bash >/dev/null 2>&1
  # Cursor has no flag to pick the worker ID, so this writes Cursor's own state file, see docs/adr/0065-workarounds-for-outside-tools-stay-until-fixed-or-broken.md
  if [ -n "$wid" ]; then
    mkdir -p ~/.cursor
    printf '{"version":1,"workerIdsByDisplayName":{"%s":"%s"}}\n' "$worker" "$wid" > ~/.cursor/agent-cli-state.json
  fi
  # git asks the helper for the token each time, so the token never sits in
  # .git/config; the image's keychain helper is dropped, as SSH cannot write
  # to the keychain.
  git config --global credential.helper ''
  git config --global --add credential.helper '!f() { . ~/.ho-env; echo username=x-access-token; echo "password=$GH_TOKEN"; }; f'
  mkdir -p ~/work && cd ~/work && rm -rf "$name"
  git clone -q --branch "$base" "$repo.git" "$name"
  cd "$name"
  (. ~/.ho-env; ~/.local/bin/agent worker --management-addr "$addr" start --name "$worker" </dev/null >~/worker.log 2>&1 &)
  for i in $(seq 1 45); do
    if curl -fsS -o /dev/null "http://$addr/readyz" 2>/dev/null; then
      w=$(grep -o "\"$worker\": *\"[0-9a-f-]*\"" ~/.cursor/agent-cli-state.json 2>/dev/null | grep -o '[0-9a-f-]\{36\}' || true)
      if [ -n "$w" ]; then echo "$w"; exit 0; fi
    fi
    sleep 2
  done
  grep -v -i keychain ~/worker.log | tail -5 >&2
  exit 1
}

main "$@"
