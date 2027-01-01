# build-report.sh: the case for audit-speed-and-cost's build_report.py.
# tests/run.sh sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

t_sc_lines_pick_tickets() {
  # Given: P4 is used too seldom, P5 saves less than its own spread, P6 saves
  # too little money, and P7 has an open issue
  temp_folder
  cp "$here/../../fixtures/speed-and-cost-report.json" "$T/report.json"
  # When
  run python3 "$here/../../../skills/audit-speed-and-cost/scripts/build_report.py" "$T/report.json"
  # Then
  eq verdicts "P1 ticket,P2 ticket,P7 known,P3 ticket,P4 small,P5 small,P6 small" \
    "$(printf '%s\n' "$out" | awk '/^P[0-9]/ { printf "%s%s %s", sep, $1, $2; sep = "," }')"
}

cases=(
  "speed and cost: the lines pick the tickets|t_sc_lines_pick_tickets"
)
