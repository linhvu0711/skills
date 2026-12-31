#!/usr/bin/env bash
# detach.sh: run a command outside the caller's process tree, so it outlives
# the agent session that started it, and print its pid.
#
#   detach.sh <log> <command> [<arg>...]
#
# The command runs in the current folder with the current environment, stdin
# from /dev/null, and stdout and stderr appended to <log>. On macOS it runs
# as a launchd job in the user's gui domain, since T3 ends every process an
# idle session started, and a launchd job is not one of them. On Linux with
# a systemd user manager it runs in its own systemd scope, so it outlives a
# T3 Code restart. Elsewhere it runs under nohup.
#
# Exit 1: launchd did not start it; the reason is the last line on stderr.
# Exit 64: a wrong command line, its usage on stderr.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$(dirname "$here")/die.sh"

[ $# -ge 2 ] || die_usage "usage: detach.sh <log> <command> [<arg>...]"
log="$1"; shift

if [ "$(uname -s)" != Darwin ]; then
  if command -v systemd-run >/dev/null && systemd-run --user --scope --quiet true >/dev/null 2>&1; then
    nohup systemd-run --user --scope --quiet --collect "$@" </dev/null >>"$log" 2>&1 &
  else
    nohup "$@" </dev/null >>"$log" 2>&1 &
  fi
  echo "$!"
  exit 0
fi

for c in launchctl plutil jq; do command -v "$c" >/dev/null || die "detach.sh needs $c"; done
case "$log" in /*) ;; *) log="$PWD/$log" ;; esac
prog="$(command -v "$1")" || die "not a command: $1"
shift
uid="$(id -u)"; now="$(date +%s)"
label="skills.detach.$now.$$"

# A job that ended stays listed, with - for its pid, until it is booted out.
# Boot out each of ours over a minute old: a younger one may be a job another
# detach.sh has booted in and not started yet. Two runs may boot out one job
# at once, so a failed bootout is left alone.
launchctl list | awk -v now="$now" '$1 == "-" && $3 ~ /^skills\.detach\.[0-9]+\.[0-9]+$/ {
  split($3, p, "."); if (now - p[3] > 60) print $3 }' |
  while IFS= read -r old; do launchctl bootout "gui/$uid/$old" 2>/dev/null || true; done

# The plist lives only until the job is booted in; launchd keeps its own copy.
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
# printf and split keep every word whole, an empty one too.
jq -n --arg label "$label" --arg cwd "$PWD" --arg log "$log" \
  --argjson argv "$(printf '%s\0' "$prog" "$@" | jq -Rsc 'split("\u0000")[:-1]')" \
  '{Label: $label, ProgramArguments: $argv, EnvironmentVariables: env, WorkingDirectory: $cwd,
    StandardInPath: "/dev/null", StandardOutPath: $log, StandardErrorPath: $log,
    RunAtLoad: false, KeepAlive: false}' >"$tmp/job.json"
plutil -convert xml1 -o "$tmp/$label.plist" "$tmp/job.json"
launchctl bootstrap "gui/$uid" "$tmp/$label.plist" 2>"$tmp/err" \
  || die "launchctl could not load the job: $(tail -1 "$tmp/err")"
# kickstart -p starts the job and prints its pid at once.
launchctl kickstart -p "gui/$uid/$label" 2>"$tmp/err" \
  || die "launchctl could not start the job: $(tail -1 "$tmp/err")"
