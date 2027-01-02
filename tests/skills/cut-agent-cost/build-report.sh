# build-report.sh: the case for cut-agent-cost's build_report.py.
# tests/run.sh sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
CR="$here/../../../skills/cut-agent-cost/scripts/build_report.py"

t_cr_adds_the_machines() {
  # Given
  temp_folder; cp "$tests_dir"/fixtures/agent-cost/*.json "$T"
  # When
  run python3 "$CR" "$T/report.json"
  # Then
  eq total "0 190" "$code $(sed -n 's/^const DATA = \(.*\);$/\1/p' "$T/report.html" | jq .total_usd)"
}

cases=("cost report: adds the machines|t_cr_adds_the_machines")
