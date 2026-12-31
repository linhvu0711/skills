#!/usr/bin/env bash
# t3-cli.sh: name the t3 command of the T3 Code chat this runs in. T3 Code
# names its own t3 in T3CODE_CLI_PATH when it sets it, so that is the t3 to
# run, whether or not one is on PATH. Some T3 builds set no T3CODE_CLI_PATH:
# then it is the t3 of the version $T3CODE_HOME/runtime/service-state.json
# names as activeVersion, since runtime/versions/ can also hold an update that
# is not running yet. Shared by orchestrate.sh, the set skills' run.md,
# project.sh, run-in-t3's kickoff.sh, and the subagent gate.
#
#   t3-cli.sh
#
# Exit 0: the path, one line. Exit 1: `stop: not inside T3 Code` on stderr.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$here/../die.sh"

t3="${T3CODE_CLI_PATH:-}"
if [ -z "$t3" ] && [ -n "${T3CODE_HOME:-}" ]; then
  version="$(jq -r '.activeVersion // empty' "$T3CODE_HOME/runtime/service-state.json" 2>/dev/null || true)"
  if [ -n "$version" ]; then
    t3="$T3CODE_HOME/runtime/versions/$version/t3"
  fi
fi
[ -n "$t3" ] && [ -x "$t3" ] || die "not inside T3 Code"
printf '%s\n' "$t3"
