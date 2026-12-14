# issue-conventions.sh: the cases for the core's issue_conventions.py.
# tests/run.sh sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

# ic_setup: a fresh temp folder T, holding the HOME every command runs with,
# and the paths of the two stores under it.
ic_setup() {
  T="$(cd "$(mktemp -d)" && pwd -P)"
  ISS="$T/home/.config/gh-issues/issue-conventions.json"
  SEED="$T/home/.config/capture/conventions.json"
}

# conv <cmd> <args...>: the conventions command, with HOME in $T and the store
# env vars unset, so every case reads and writes the default paths.
conv() {
  run env -u GH_ISSUE_STORE -u CAPTURE_STORE HOME="$T/home" python3 "$here/../../../core/github/issue_conventions.py" "$@"
}

set_types() { conv set O/R --style colon --word fix=bug; }

t_ic_get_miss() {
  # Given
  ic_setup; set_types
  # When
  conv get o/other
  # Then
  eq exit 3 "$code"
  eq stdout MISS "$out"
}

t_ic_set_get() {
  # Given
  ic_setup; set_types
  # When
  conv get o/r
  # Then
  eq exit 0 "$code"
  eq entry '{"style":"colon","words":{"fix":"bug"}}' "$(jq -c 'del(.learned_at)' <<<"$out")"
}

t_ic_old_entry_no_labels() {
  # Given: an entry saved before, with its size label names
  ic_setup; mkdir -p "$(dirname "$ISS")"
  printf '%s\n' '{"o/r":{"style":"bracket","words":{},"size":{"XS":"XS","S":"S","M":"M","L":"L","XL":"XL","XXL":"XXL"},"learned_at":"2026-01-01"}}' > "$ISS"
  # When
  conv get o/r
  # Then
  eq exit 0 "$code"
  eq entry '{"learned_at":"2026-01-01","style":"bracket","words":{}}' "$(jq -c . <<<"$out")"
}

t_ic_set_twice() {
  # Given
  ic_setup; set_types
  conv set o/r --style bracket
  # When
  conv get o/r
  # Then
  eq exit 0 "$code"
  eq entry '{"style":"bracket","words":{}}' "$(jq -c 'del(.learned_at)' <<<"$out")"
}

t_ic_seed_set_get() {
  # Given
  ic_setup
  conv seed-set o/r --prefix "[seed] " --sampled 12
  # When
  conv seed-get o/r
  # Then
  eq exit 0 "$code"
  eq entry '{"prefix":"[seed] ","sampled":12}' "$(jq -c 'del(.learned_at)' <<<"$out")"
}

t_ic_forget() {
  # Given
  ic_setup; set_types
  conv forget o/r
  # When
  conv get o/r
  # Then
  eq "get exit and stdout" "3 MISS" "$code $out"
}

t_ic_seed_forget() {
  # Given
  ic_setup
  conv seed-set o/r --prefix "[seed] "
  conv seed-forget o/r
  # When
  conv seed-get o/r
  # Then
  eq "seed-get exit and stdout" "3 MISS" "$code $out"
}

t_ic_save_keeps_other_temp() {
  # Given: another save's temp file beside the store, under the old fixed name
  ic_setup; mkdir -p "$(dirname "$ISS")"; printf 'other\n' > "$ISS.tmp"
  # When
  set_types
  # Then
  eq exit 0 "$code"
  eq "other temp" "other" "$(cat "$ISS.tmp")"
  eq files "issue-conventions.json issue-conventions.json.tmp" "$(cd "$(dirname "$ISS")" && ls -A | tr '\n' ' ' | sed 's/ $//')"
}

cases=(
  "conventions: a save keeps another save's temp file and leaves none of its own|t_ic_save_keeps_other_temp"
  "conventions: get on a repo never learned prints MISS|t_ic_get_miss"
  "conventions: set saves style and words, and get reads them back|t_ic_set_get"
  "conventions: an entry saved before shows no label names|t_ic_old_entry_no_labels"
  "conventions: a second set replaces the first|t_ic_set_twice"
  "conventions: seed-set saves the prefix and seed-get reads it|t_ic_seed_set_get"
  "conventions: forget drops the issue types|t_ic_forget"
  "conventions: seed-forget drops the seed entry|t_ic_seed_forget"
)
