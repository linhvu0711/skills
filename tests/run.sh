#!/usr/bin/env bash
# run.sh: runs the test cases of the repo, or of the test files it is given.
# It sources lib.sh, the helpers, the one fake gh, and the fake curl that every
# case shares, then sources each test file in turn and starts that file's
# cases.
#
#   tests/run.sh [test-file...]
#
# With no file, it runs the cases of every test file; a named file runs only
# that file's cases. A name that is not a test file stops with exit 64 before
# any case starts. The runner's own cases are in tests/runner/run.sh.
#
# Each case runs as a background job, one per CPU core at a time. It starts in
# an empty temp folder with set -e on and its own fake home, builds its own git
# repo in a temp folder, copies the repo's scripts/ folder in, and runs the command
# there. Each case's temp folders go when the case ends.
#
# Prints `ok <case>` or `FAIL <case>: <why>` per case, in case order, then
# `<p> passed, <f> failed`. Exit 1 when any case failed.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$here/lib.sh"
. "$here/../core/die.sh"

# run_init: a new run: an empty run folder, a pipe that holds one token per
# CPU core, and the counters. A case starts only when it takes a token, and
# its job gives the token back when the case ends, so at most one case per
# core runs at once. A pipe, not `wait -n`: macOS ships Bash 3.2, which has
# no `wait -n`.
run_init() {
  local n
  run_dir="$(mktemp -d)"; mkfifo "$run_dir/slots"; exec 9<>"$run_dir/slots"
  n="$(getconf _NPROCESSORS_ONLN)"
  while [ "$n" -gt 0 ]; do printf '\n' >&9; n=$((n - 1)); done
  names=(); started=0; printed=0; pass=0; fail=0
}

# run_cases: start each case of `cases` as a background job, in a subshell
# with set -e on, from a new empty temp folder that git finds no repo above,
# with its own fake home. The folder sits in a root that is the case's
# TMPDIR, with the mktemp wrapper first on PATH, and the root is removed when
# the case ends, pass or fail. The job keeps the case's output and exit code
# in the run folder; the exit code is written under a temp name and renamed,
# so run_print never reads half of it. Then print the cases that have ended.
run_cases() {
  local c fn
  for c in "${cases[@]}"; do
    fn="${c##*|}"; started=$((started + 1)); names[started]="${c%%|*}"
    read -r -u 9 _
    (
      root="$(mktemp -d)"
      # No case writes a Python cache, since many cases copy core/ while others run its Python.
      set +e; ( set -e; export TMPDIR="$root" PATH="$case_bin:$PATH" PYTHONDONTWRITEBYTECODE=1; cd "$(mktemp -d)"; export GIT_CEILING_DIRECTORIES="$(dirname "$PWD")"; fake_home; "$fn" ) >"$run_dir/$started.log" 2>&1; rc=$?
      rm -rf "$root"
      printf '%s' "$rc" > "$run_dir/$started.rc.tmp"; mv "$run_dir/$started.rc.tmp" "$run_dir/$started.rc"
      printf '\n' >&9
    ) &
    run_print
  done
}

# run_print: print each ended case in case order, up to the first that still
# runs, as `ok <name>` or `FAIL <name>: <why>`, and add to pass and fail.
run_print() {
  local n
  while [ -e "$run_dir/$((printed + 1)).rc" ]; do
    n=$((printed + 1)); printed="$n"
    if [ "$(cat "$run_dir/$n.rc")" -eq 0 ]; then
      printf 'ok %s\n' "${names[n]}"; pass=$((pass + 1))
    else
      printf 'FAIL %s: %s\n' "${names[n]}" "$(tail -1 "$run_dir/$n.log")"; fail=$((fail + 1))
    fi
  done
}

# run_wait: wait for every case of the run, then print the rest. A case whose
# job ended with no exit code, as when its temp root could not be made, is a
# FAIL, so a run never passes with a case that did not run.
run_wait() {
  wait; run_print
  while [ "$printed" -lt "$started" ]; do
    printed=$((printed + 1))
    printf 'FAIL %s: no result\n' "${names[printed]}"; fail=$((fail + 1))
    run_print
  done
}

# The test files to run: every file the globs find, or the files named, in
# the order given. A name that is no test file stops before any case starts.
all=("$here"/*/*.sh "$here"/core/*/*.sh "$here"/skills/*/*.sh)
files=("${all[@]}")
if [ $# -gt 0 ]; then
  files=()
  for a in "$@"; do
    p="$(cd "$(dirname "$a")" 2>/dev/null && pwd -P || true)/$(basename "$a")"
    known=no
    for f in "${all[@]}"; do [ "$f" != "$p" ] || known=yes; done
    [ "$known" = yes ] || die_usage 'usage: tests/run.sh [test-file...]' "not a test file: $a"
    files+=("$p")
  done
fi

run_tmp="$(mktemp -d)"; case_bin="$run_tmp/case-bin"; mkdir -p "$case_bin"
# A case that links mktemp into a PATH of its own links this wrapper, so the
# wrapper names the real mktemp by its full path.
{ printf '#!/bin/sh\nreal='\''%s'\''\n' "$(command -v mktemp)"; cat <<'EOF'
# macOS mktemp ignores TMPDIR when it gets no template (man mktemp), so a
# case's temp files would land outside its root; -p puts them there.
# A call that names -p, as a nested runner's own wrapper makes, goes
# through as it is.
for a in "$@"; do case "$a" in *XXX*|-p) exec "$real" "$@" ;; esac; done
[ -n "${TMPDIR:-}" ] || exec "$real" "$@"
exec "$real" -p "$TMPDIR" "$@"
EOF
} > "$case_bin/mktemp"
chmod +x "$case_bin/mktemp"
# Each test file is sourced only after the jobs of the file before have
# started, and a job keeps the functions it started with, so a helper name in
# one file never replaces another file's.
run_init
trap 'rm -rf "$run_tmp" "$run_dir"' EXIT
# ${files[@]+...}: Bash 3.2 calls an empty array unbound under set -u.
for f in ${files[@]+"${files[@]}"}; do
  cases=(); . "$f"; run_cases
done
run_wait
printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
