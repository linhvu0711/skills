# check-data.sh: the cases for create-diagram's check_data.py. tests/run.sh
# sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

check_data() { run python3 "$here/../../../skills/create-diagram/scripts/check_data.py" "$@"; }

# nest_page <inner members>: a flowchart page with nodes n1 and n2, group A
# holding group B, and group B holding the given JSON members, as
# $T/nest.html. Sets T (the temp folder).
nest_page() {
  T="$(cd "$(mktemp -d)" && pwd -P)"
  local data='{"type":"flowchart","title":"Nest","nodes":[{"id":"n1","label":"One","x":0,"y":0},{"id":"n2","label":"Two","x":1,"y":0}],"groups":[{"id":"A","label":"Outer","members":["B"]},{"id":"B","label":"Inner","members":'"$1"'}]}'
  sed "s/^const DATA = {};\$/const DATA = $data;/" "$here/../../../skills/create-diagram/assets/shell.html" > "$T/nest.html"
}

t_check_data_nested_groups() {
  # Given
  nest_page '["n1","n2"]'
  # When
  check_data "$T/nest.html"
  # Then
  eq exit 0 "$code"
  eq stdout "ok: flowchart, 2 nodes, 0 edges" "$out"
}

t_check_data_group_cycle() {
  # Given: group B also holds group A
  nest_page '["n1","n2","A"]'
  # When
  check_data "$T/nest.html"
  # Then
  eq exit 1 "$code"
  eq stderr 'group "A": nested groups form a cycle: A > B > A' "$err"
}

cases=(
  "check_data passes nested groups|t_check_data_nested_groups"
  "check_data refuses groups nested in a cycle|t_check_data_group_cycle"
)
