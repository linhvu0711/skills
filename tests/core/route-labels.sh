# route-labels.sh: the cases for the core's route/labels.sh, the label
# rule the Router, run-in-t3's kickoff.sh, and the orchestrator's check read.
# tests/run.sh sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

L="$here/../../core/route/labels.sh"

# kl_size <label>: size_of on the label, in a fresh shell that sourced L.
kl_size() {
  T="$(cd "$(mktemp -d)" && pwd -P)"
  run bash -c '. "$1"; size_of "$2"' _ "$L" "$1"
}

t_kl_size_slash() {
  # Given: labels.sh sourced
  # When
  kl_size size/M
  # Then
  eq stdout M "$out"
}

t_kl_size_words() {
  # Given: labels.sh sourced
  # When
  kl_size "Size: Medium"
  # Then
  eq stdout M "$out"
}

t_kl_no_size() {
  # Given: labels.sh sourced
  # When
  kl_size p1
  # Then
  eq stdout "" "$out"
}

t_kl_numbered_no_size() {
  # Given: labels.sh sourced
  # When
  local l got="" sep=""
  for l in S1 S-1; do
    kl_size "$l"
    got="$got$sep$out"; sep=,
  done
  # Then
  eq sizes "," "$got"
}

t_kl_size_with_range() {
  # Given: labels.sh sourced
  # When
  local l got="" sep=""
  for l in "Size: S (10-29)" "Size: S (10–29)"; do
    kl_size "$l"
    got="$got$sep$out"; sep=,
  done
  # Then
  eq sizes "S,S" "$got"
}

t_kl_size_xxl() {
  # Given: labels.sh sourced
  # When
  kl_size size/XXL
  # Then
  eq stdout XXL "$out"
}

t_kl_label_spec() {
  # Given: labels.sh sourced
  T="$(cd "$(mktemp -d)" && pwd -P)"
  local l got="" sep=""
  for l in manual seed bug "Size: Medium" difficulty/easy difficulty/medium difficulty/hard; do
    # When
    run bash -c '. "$1"; label_spec "$2"' _ "$L" "$l"
    got="$got$sep$(head -1 <<<"$out")"; sep=,
  done
  # Then
  eq colors "6E7781,C5DEF5,8250DF,3FA9B0,F4C2E0,E26FB4,A8236F" "$got"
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
  "size/M reads as M|t_kl_size_slash"
  "Size: Medium reads as M|t_kl_size_words"
  "p1 is no size|t_kl_no_size"
  "a numbered label such as S1 is no size|t_kl_numbered_no_size"
  "a size label with a line range reads as its size|t_kl_size_with_range"
  "an XXL label is XXL|t_kl_size_xxl"
  "label_spec gives each answer label its color|t_kl_label_spec"
  "size_total bands the summed sizes|t_kl_size_total"
)
