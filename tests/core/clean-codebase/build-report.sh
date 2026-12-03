# build-report.sh: the cases for the core's clean-codebase build_report.py.
# tests/run.sh sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

build_report() { run python3 "$here/../../../core/clean-codebase/build_report.py" "$@"; }

# rows_file <changes>: a whole rows file whose `changes` is the given JSON,
# as $T/rows.json, or with no `changes` key for `-`. Sets T (the temp folder).
rows_file() {
  T="$(cd "$(mktemp -d)" && pwd -P)"
  local changes='"changes":'"$1"','
  [ "$1" = - ] && changes=''
  printf '{"skill":"audit-tech-debt","repo":"acme/shop","commit":"abc1234","date":"2026-12-01","scope":"whole repo","new":0,"kinds":[{"id":"dead","title":"Dead code"}],%s"rows":[]}\n' "$changes" > "$T/rows.json"
}

t_build_report_whole_file() {
  # Given
  rows_file '[]'
  # When
  build_report "$T/rows.json"
  # Then
  eq exit 0 "$code"
  eq stdout "page: $T/rows.html" "$out"
}

t_build_report_no_changes() {
  # Given: the whole file with no `changes` key
  rows_file -
  # When
  build_report "$T/rows.json"
  # Then
  eq exit 1 "$code"
  eq stderr 'rows file: no "changes"' "$err"
  eq page no "$([ -e "$T/rows.html" ] && echo yes || echo no)"
}

t_build_report_changes_not_list() {
  # Given: the whole file with `changes` null
  rows_file null
  # When
  build_report "$T/rows.json"
  # Then
  eq exit 1 "$code"
  eq stderr 'rows file: "changes" is not a list' "$err"
  eq page no "$([ -e "$T/rows.html" ] && echo yes || echo no)"
}

cases=(
  "build_report builds a whole rows file|t_build_report_whole_file"
  "build_report stops on a rows file with no changes|t_build_report_no_changes"
  "build_report stops on a changes that is not a list|t_build_report_changes_not_list"
)
