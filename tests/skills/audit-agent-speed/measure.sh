# measure.sh: the case for audit-agent-speed's measure.py.
# tests/run.sh sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
ME="$here/../../../skills/audit-agent-speed/scripts/measure.py"

t_me_failed_run_is_no_time() {
  # Given
  temp_folder
  # When
  run python3 "$ME" --folder "$T" 'echo no such package; exit 3'
  # Then
  eq failed "0 true null" "$code $(jq -r '.commands[0] | "\(.failed | contains("no such package")) \(.median_s)"' <<<"$out")"
}

cases=("measure: a failed run is no time|t_me_failed_run_is_no_time")
