# run.sh: the cases for the test runner, tests/run.sh.
# tests/run.sh sources this file after lib.sh and runs its cases.

# runner_copy: a copy of the runner in $T/r with three test files, one for
# each of its globs: tests/scripts/a.sh, tests/core/x/b.sh, and
# tests/skills/y/c.sh, whose one case each touches $MARKS/<a|b|c>. Keeps a T
# that is already set. Sets T and MARKS.
runner_copy() {
  [ -n "${T:-}" ] || T="$(cd "$(mktemp -d)" && pwd -P)"
  MARKS="$T/marks"; export MARKS
  mkdir -p "$T/r/tests/scripts" "$T/r/tests/core/x" "$T/r/tests/skills/y" "$T/r/core" "$T/r/scripts" "$MARKS"
  cp "$tests_dir/run.sh" "$T/r/tests/run.sh"
  cp "$tests_dir/lib.sh" "$T/r/tests/lib.sh"; cp "$tests_dir/../core/die.sh" "$T/r/core/die.sh"
  local f n
  for f in scripts/a core/x/b skills/y/c; do
    n="${f##*/}"
    printf 't_%s() { touch "$MARKS/%s"; }\ncases=("%s|t_%s")\n' "$n" "$n" "$n" "$n" >"$T/r/tests/$f.sh"
  done
}

# t_runner_keeps_cases_out_of_caller: from a caller repo with an origin, a
# copy of the runner runs two broken cases. One fails, then would write a
# marker. One loses its cd behind `|| true`, then commits and pushes. Both
# report FAIL; the caller and its origin are unchanged and no marker exists.
t_runner_keeps_cases_out_of_caller() {
  # Given: a caller repo with an origin, and a test file of two broken cases
  repo; runner_copy
  git init -q --bare "$T/origin.git"; git remote add origin "$T/origin.git"
  git push -q origin HEAD:refs/heads/main
  local head; head="$(git rev-parse HEAD)"
  printf 't_stops_at_error() { false; touch "%s/marker"; }\n' "$T" >"$T/r/tests/scripts/broken.sh"
  printf 't_lost_cd() { cd "%s/missing" 2>/dev/null || true; git commit -q --allow-empty -m lost; git push -q origin HEAD:refs/heads/lost; }\n' "$T" >>"$T/r/tests/scripts/broken.sh"
  printf 'cases=("stops|t_stops_at_error" "lost|t_lost_cd")\n' >>"$T/r/tests/scripts/broken.sh"
  # When
  run bash "$T/r/tests/run.sh" "$T/r/tests/scripts/broken.sh"
  # Then
  eq exit 1 "$code"
  eq "last line" "0 passed, 2 failed" "$(printf '%s\n' "$out" | tail -1)"
  eq marker no "$([ -e "$T/marker" ] && echo yes || echo no)"
  eq "caller HEAD" "$head" "$(git -C "$R" rev-parse HEAD)"
  eq "origin branches" refs/heads/main "$(git -C "$T/origin.git" for-each-ref --format='%(refname)' refs/heads)"
}

# t_runner_removes_case_temp_folders: a copy of the runner runs one passing
# and one failing case, each making a temp folder and a temp file with a bare
# mktemp. None of the four is left after either case.
t_runner_removes_case_temp_folders() {
  # Given: a passing and a failing case that each note the temp paths they make
  runner_copy
  printf 't_temp_pass() { mktemp -d >>"%s/made.pass"; mktemp >>"%s/made.pass"; }\n' "$T" "$T" >"$T/r/tests/scripts/temp.sh"
  printf 't_temp_fail() { mktemp -d >>"%s/made.fail"; mktemp >>"%s/made.fail"; false; }\n' "$T" "$T" >>"$T/r/tests/scripts/temp.sh"
  printf 'cases=("pass|t_temp_pass" "fail|t_temp_fail")\n' >>"$T/r/tests/scripts/temp.sh"
  local p left=""
  # When
  run bash "$T/r/tests/run.sh" "$T/r/tests/scripts/temp.sh"
  # Then
  eq exit 1 "$code"
  eq "last line" "1 passed, 1 failed" "$(printf '%s\n' "$out" | tail -1)"
  cat "$T/made.pass" "$T/made.fail" >"$T/made"
  while IFS= read -r p; do [ ! -e "$p" ] || left="$left $p"; done <"$T/made"
  eq "temp left" "" "$left"
}

# t_runner_runs_named_file: a run that names a.sh runs only a.sh's case.
t_runner_runs_named_file() {
  # Given
  runner_copy
  # When
  run bash "$T/r/tests/run.sh" "$T/r/tests/scripts/a.sh"
  # Then
  eq exit 0 "$code"
  eq marks a "$(ls "$MARKS")"
}

# t_runner_runs_named_files: a run that names a.sh and b.sh runs their cases
# and not c.sh's.
t_runner_runs_named_files() {
  # Given
  runner_copy
  # When
  run bash "$T/r/tests/run.sh" "$T/r/tests/scripts/a.sh" "$T/r/tests/core/x/b.sh"
  # Then
  eq exit 0 "$code"
  eq marks "a b " "$(ls "$MARKS" | tr '\n' ' ')"
}

cases=(
  "runner keeps a broken case out of the caller repo|t_runner_keeps_cases_out_of_caller"
  "runner removes each case's temp folders|t_runner_removes_case_temp_folders"
  "runner runs only the test file it is given|t_runner_runs_named_file"
  "runner runs only the test files it is given, several|t_runner_runs_named_files"
)
