# detach.sh: the cases for the core's detach.sh, which starts the watcher and
# the page server outside the session's process tree. tests/run.sh sources
# this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

F="$here/../../../core/detach/detach.sh"

# dt_end <pid>: end the detached command, and on macOS boot out its launchd
# job too, so no case leaves a process or a job.
dt_end() {
  local label=""
  [ "$(uname -s)" != Darwin ] || label="$(launchctl list | awk -v p="$1" '$1 == p {print $3}')"
  kill "$1" 2>/dev/null || true
  [ -z "$label" ] || launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
}

t_dt_keeps_folder_env() {
  # Given: a folder T that holds a log with one line, a pipe the command
  # writes to once its lines are out, and DETACH_TEST in the environment
  T="$(cd "$(mktemp -d)" && pwd -P)"; cd "$T"
  echo earlier > "$T/log"
  mkfifo "$T/ready"; exec 3<>"$T/ready"
  export DETACH_TEST=bar
  # When
  run bash "$F" "$T/log" sh -c "pwd -P; echo \"\$DETACH_TEST\"; echo up > '$T/ready'; exec sleep 30"
  trap "dt_end $out" EXIT
  read -t 10 -r -u 3 _
  # Then
  eq log "$(printf 'earlier\n%s\nbar' "$T")" "$(cat "$T/log")"
}

t_dt_launchd_job() {
  # Given: a temp folder T
  T="$(cd "$(mktemp -d)" && pwd -P)"
  # When
  run bash "$F" "$T/log" sleep 30
  trap "dt_end $out" EXIT
  # Then
  eq job yes "$(launchctl list | awk -v p="$out" '$1 == p {print "yes"}')"
}

t_dt_own_scope() {
  # Given: a temp folder T with a readiness pipe on a Linux host with a
  # systemd user manager
  T="$(cd "$(mktemp -d)" && pwd -P)"
  mkfifo "$T/ready"; exec 3<>"$T/ready"
  # When
  run bash "$F" "$T/log" sh -c "echo up > '$T/ready'; exec sleep 30"
  trap "dt_end $out" EXIT
  read -t 10 -r -u 3 _
  # Then
  local same="no"
  [ "$(cat "/proc/$out/cgroup")" != "$(cat /proc/self/cgroup)" ] || same="yes"
  eq same no "$same"
}

cases=(
  "a detached command keeps the caller's folder and environment|t_dt_keeps_folder_env"
)
# launchd is macOS's, and CI runs on Linux.
[ "$(uname -s)" != Darwin ] || cases+=("a detached command runs as a launchd job|t_dt_launchd_job")
# systemd user scopes are Linux's, when a user manager answers.
if [ "$(uname -s)" = Linux ] && command -v systemd-run >/dev/null && systemd-run --user --scope --quiet true >/dev/null 2>&1; then
  cases+=("a detached command runs in its own systemd scope|t_dt_own_scope")
fi
