# labels.sh: the cases for the core's route/labels.sh, the label
# rule the Router, run-in-t3's kickoff.sh, and the orchestrator's check read.
# tests/run.sh sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

L="$here/../../../core/route/labels.sh"

t_kl_canonical_sizes() {
  # Given: labels.sh sourced, one issue per list of labels
  T="$(cd "$(mktemp -d)" && pwd -P)"
  local labels got="" sep=""
  for labels in '["size/M"]' '["size/xxl"]' '["Size: Medium"]' '["Size: Medium","ready-to-build"]' '["S1"]'; do
    # When
    run bash -c '. "$1"; issue_kind "{\"labels\": $2}"' _ "$L" "$labels"
    got="$got$sep$out"; sep=,
  done
  # Then
  eq kinds "ticket M,ticket XXL,unlabeled,ticket,unlabeled" "$got"
}

t_kl_size_total() {
  # Given: labels.sh sourced
  T="$(cd "$(mktemp -d)" && pwd -P)"
  local sizes got="" sep=""
  for sizes in "S S" "M M" "XS S" "L"; do
    # When
    run bash -c '. "$1"; shift; size_total "$@"' _ "$L" $sizes
    got="$got$sep$out"; sep=" "
  done
  # Then
  eq totals "M L S L" "$got"
}

cases=(
  "only a size/<x> label is a size|t_kl_canonical_sizes"
  "size_total bands the summed sizes|t_kl_size_total"
)
