#!/usr/bin/env bash
# box.sh: hold the one proofbox Sandbox of a build-and-prove run, and write its
# checks.txt. Coding runs on the local machine; the Gates the PR's CI does not
# run, and for a plan with UI walks the app and the walks, run in this Sandbox.
# A plan with no UI starts it only for such a Gate.
#
#   box.sh auth <linux|macos>
#   box.sh up <proof-dir> <worktree> <linux|macos> <owner/repo>
#   box.sh run <proof-dir> [--from <folder>] -- <command>...
#   box.sh start <proof-dir> [--from <folder>] [--url <url>] -- <Run line>
#   box.sh stop <proof-dir> [--url <url>]
#   box.sh open <proof-dir> -- <command>...
#   box.sh close <proof-dir> [--out <file>]
#   box.sh fit <proof-dir> [<w>,<h>]
#   box.sh gates <proof-dir> [--ci <worktree> <base>]
#                [--on-local <command>]...
#                [--not-run <command> <why>]... [--no-saved] -- <command>...
#   box.sh perf <proof-dir> <line>
#   box.sh down <proof-dir>
#
# auth first checks that `proofbox click --help` lists --mark, which the walker
# sets on each step's action; an older proofbox stops it with `stop: proofbox
# is too old: run proofbox update`. Then it checks the login of the Provider
# that ~/.config/proofbox/config picks for the OS (namespace when it names
# none), from `proofbox auth status --json`, so a run can stop before any
# work. Logged in, or no login needed: it prints PROVIDER=<name>.
#
# up creates the Sandbox with the repo's setup script, and its Secrets file and
# size when there are, from ~/.agents/proofbox/<owner>-<repo>/: setup-<os>.sh,
# app.env, passed as --secrets, and size, one line such as 8x16, passed as
# --size; with no size file it passes no --size, so proofbox's default applies. It passes no
# --provider, so ~/.config/proofbox/config picks it. It shows on stderr every
# line proofbox prints while it makes the Sandbox: the Setup script's last
# lines when it fails, the Snapshot line when it reuses one.
# The idle time is 30m on linux and 10m on macos, where a minute costs ten
# times more and a new Sandbox costs 1 to 3. It passes no --max-life, so
# proofbox's 3h applies, which every Namespace plan allows. The state goes in
# <proof-dir>/box.env as KEY=value lines: BOX_ID, BOX_OS, BOX_WORK,
# BOX_SETUP, BOX_ENV, BOX_REMADE, BOX_SIZE, and BOX_TREE, the tree the Sandbox
# holds: `base` after an upload with --from, `branch` after any other upload or
# a create.
#
# run uploads the worktree's changed files, runs the command in the Sandbox,
# and exits with its code. --from uploads that folder instead, such as a copy
# of the base for before shots; the next run without it puts the worktree
# back. proofbox uploads only a git folder, so a <folder> in no git repo gets a
# .git for the upload and loses it right after. A Sandbox that is gone (idle, or past its max life) at the upload or
# the exec is made again once, from the same setup, and the command runs
# again; BOX_REMADE counts these. Each upload notes its tree in BOX_TREE.
#
# start starts the app in the Sandbox from the plan's Run line, after the same
# upload and one remake as run: the Run line runs as `sh -c`, with its output in
# /tmp/app.log, in its own process group, whose id goes in /tmp/app.pid, so
# stop reaches every process it starts. It prints TREE=base or TREE=branch,
# the tree it runs, then SANDBOX=<id>, the Sandbox it runs in, a new one after
# a remake. With --url it then waits up to 120 s for the URL to
# answer, one try every 2 s; it does not: the log's last 50 lines on stderr,
# the app's group stopped as stop does, then a stop.
#
# stop sends TERM to the app's process group, waits up to 30 s for it to end,
# then sends KILL. With --url it then waits up to 30 s, one try a second, until
# nothing answers there (curl exits 7), so the port is free for the next start;
# still answering is a stop. It stops by the group's id, never by name: pkill
# and killall can match the shell that runs them. A Sandbox gone under it has
# no app to stop: it says so and exits 0.
#
# open and close are the walker's: open writes the browser starter,
# walk-browser.cjs, to /tmp/pb-walk/walk-browser, then runs its command, a
# browser or a terminal window, with /tmp/pb-walk first on PATH and
# WALK_BROWSER_LOG set to the browser log, walk_log below, in its own process
# group, whose id goes in
# /tmp/walk-open.pid; close ends that group as stop does, with a 10 s wait, and
# exits 0 when the window already closed. With --out, close then copies the
# browser log to <file> next to the video: `none` when the log is empty,
# `missing: <the log's path>` when there is no log. Either way it removes that log, so the next video's log holds only its
# own lines. Neither uploads or makes a gone Sandbox again: proofbox's `Sandbox <id> is gone` line reaches stderr and the
# exit code is proofbox's, so the walker sees the Sandbox died.
#
# fit is the walker's check before a recording: does the whole page, in the
# active window, show above the taskbar or the Dock? On linux it reads the
# window's bottom with xdotool and the bottom of the screen's work area, the
# screen less fluxbox's taskbar, with xprop, and prints `TALL ...` and exits 3
# when the window runs past the free bottom. On macos it reads the front app's
# first visible layer-0 window and the free area above the Dock with
# `osascript -l JavaScript`, which needs no permission. macOS shrinks a window
# that is too tall until it stops at the Dock, while the page keeps its
# height, so on macos fit reads the window's height: given the page size the
# walk asked for, <w>,<h>, it prints `TALL ...` and exits 3 when the window is
# shorter than <h> plus the browser bars, 80 px; with no size, as for an app
# that fills the screen, it never prints `TALL` on macos. Linux takes no size.
# A page that fits prints `FIT window bottom <b> · screen bottom <s>`. On
# both, a window whose right
# edge is past the screen's, the work area's on linux and the screen's on
# macos, prints `WIDE window right <r> · screen right <s>` and exits 3; a
# window too tall and too wide prints the `TALL` line, then the `WIDE` line.
# A page cannot tell: Playwright makes its screen size the viewport's. A
# measure that fails, or finds no front window, stops with `cannot measure
# the window: <why>`. Like open, it neither uploads nor makes a gone Sandbox
# again.
#
# gates runs each command, in order, as `sh -c '<command>'`, through the same
# upload and one remake as run. Each command's output goes to its own file in a
# box-gates.* temp folder, outside the proof folder, named on stderr as
# `logs: <folder>`. It writes <proof-dir>/checks.txt fresh, one line per
# command: `<command> · <short SHA> · <last non-empty output line> (sandbox)`.
# A command that exits non-zero gets `<command> · <short SHA> · red, exit
# <code>: <last non-empty output line> (sandbox)` and a stderr line
# `red: <command> · exit <code> · output <file>`; the other commands still run.
# A red command that exits 127 or prints `not found` also gets `missing tool:
# <command> · <that line>` on stderr. gates exits 3 when any command is red,
# 0 when all are green. A stop leaves the old checks.txt as it was.
#
# The caller names its special Gates as options, and gates writes their lines
# after the others, each kind in the order given:
#   --on-local <command>      a Gate the Sandbox cannot run, such as one that
#                             needs Docker: it runs on the local machine in the
#                             worktree, its line ending `(local machine)`.
#   --not-run <command> <why> a Gate that runs nowhere: `<command> · <short
#                             SHA> · not run: <why>`.
# A call that names a special Gate saves the set in <proof-dir>/box-gates.txt,
# in place of the saved one; a call that names none runs the saved set again.
# --no-saved runs none of the saved set and saves the call's own, which may be
# empty. A special Gate's command and why hold no tab or newline, since the
# saved set keeps one Gate per line.
# A Gate after -- that is a special Gate runs only as that special Gate. At
# least one Gate, of any kind.
#
# gates --ci <worktree> <base> leaves to the PR's CI each Gate after -- and
# each --on-local Gate that ci-covers.sh finds in <worktree>'s workflows, read
# against the files the branch changes since <base>, as origin/main, with the
# same `not run: CI runs it` line, and runs the rest as above; the other
# --on-local Gates run on the local machine. It loads the Sandbox only when a
# Gate after -- is left for it. With none up, gates exits 4 before it runs any
# Gate or needs proofbox, so the caller can start one and call again. The
# short SHA comes from <worktree>.
#
# perf saves the perf line in <proof-dir>/box-perf.txt and writes it into
# checks.txt, in place of the perf line it saved before. gates writes the saved
# line last on every call, with the SHA it was measured on. perf needs no
# proofbox.
#
# up with a box.env already in <proof-dir> reuses that Sandbox and prints its
# id; it creates nothing.
#
# down deletes the Sandbox and the state, and prints REMADE=<n>. With no
# Sandbox started it prints REMADE=0 and exits 0, and needs no proofbox.
#
# Exit 1, in every verb: `stop: <why>` as the last stderr line. An upload that
# fails for another reason than a gone Sandbox is a stop too.
# Exit 4, gates only: a Gate is left for the Sandbox and none is up.
# Exit 64: a wrong command line, `stop: <why>` when there is one, then the
# usage, on stderr.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$here/../../../core/die.sh"

scratch="$(mktemp -d)"; tmps=(); made=""
trap 'rm -rf "$scratch" ${made:+"$made"} ${tmps[@]+"${tmps[@]}"}' EXIT

# beside <file>: set `t` to a temp file next to <file>, to write whole and then
# move into place.
beside() { t="$(mktemp "$(dirname "$1")/.$(basename "$1").XXXXXX")"; tmps+=("$t"); }

idle() { [ "$1" = macos ] && echo 10m || echo 30m; }

walk_log=/tmp/walk-browser.log
# The browser bars on the macos Sandbox, measured for core/plan/plan.md § Facts.
mac_bars=80
cover="$here/../../../core/github/ci-covers.sh"

usage="usage: box.sh auth <linux|macos> | up <proof-dir> <worktree> <linux|macos> <owner/repo> | run <proof-dir> [--from <folder>] -- <command>... | start <proof-dir> [--from <folder>] [--url <url>] -- <Run line> | stop <proof-dir> [--url <url>] | open <proof-dir> -- <command>... | close <proof-dir> [--out <file>] | fit <proof-dir> [<w>,<h>] | gates <proof-dir> [--ci <worktree> <base>] [--on-local <command>]... [--not-run <command> <why>]... [--no-saved] -- <command>... | perf <proof-dir> <line> | down <proof-dir> | gates exits 3 on a red Gate and 4 when a Gate is left for the Sandbox and none is up"
verb="${1:-}"; [ $# -gt 0 ] && shift
case "$verb" in up|run|start|stop|open|close|fit|gates|perf|down|auth) ;; *) die_usage "$usage" ;; esac
# up and auth call proofbox with no Sandbox loaded; every other verb checks in load.
case "$verb" in up|auth) command -v proofbox >/dev/null || die "proofbox is not installed" ;; esac

# create: make a Sandbox from the BOX_* values and write the state. proofbox's
# stderr reaches the caller live; a copy is kept for its last line.
create() {
  local args=(create --os "$BOX_OS" --work "$BOX_WORK" --setup "$BOX_SETUP") login
  [ -z "$BOX_ENV" ] || args+=(--secrets "$BOX_ENV")
  [ -z "$BOX_SIZE" ] || args+=(--size "$BOX_SIZE")
  args+=(--idle "$(idle "$BOX_OS")")
  pb keep show "${args[@]}"
  if [ "$rc" -ne 0 ]; then
    login="$(grep -o 'proofbox auth login [a-z]*' <<<"$why" || true)"
    [ -z "$login" ] || die "log in first: $login"
    die "${why:-proofbox create failed}"
  fi
  BOX_ID="$(tail -n 1 <<<"$got")"
  # create uploads --work, the worktree.
  BOX_TREE=branch
  save
}

# save: write the state under a temp name, then move it into place, so a stop
# mid-write leaves the old file whole.
save() {
  local t
  beside "$dir/box.env"
  printf 'BOX_ID=%s\nBOX_OS=%s\nBOX_WORK=%s\nBOX_SETUP=%s\nBOX_ENV=%s\nBOX_REMADE=%s\nBOX_SIZE=%s\nBOX_TREE=%s\n' \
    "$BOX_ID" "$BOX_OS" "$BOX_WORK" "$BOX_SETUP" "$BOX_ENV" "$BOX_REMADE" "$BOX_SIZE" "$BOX_TREE" > "$t"
  mv "$t" "$dir/box.env"
}

# load: read the state as text, its eight keys only; the file never runs.
load() {
  command -v proofbox >/dev/null || die "proofbox is not installed"
  [ -f "$dir/box.env" ] || die "no Sandbox for $dir; run box.sh up first"
  BOX_ID=""; BOX_OS=""; BOX_WORK=""; BOX_SETUP=""; BOX_ENV=""; BOX_REMADE=0; BOX_SIZE=""; BOX_TREE=""
  local k v
  while IFS='=' read -r k v; do
    case "$k" in
      BOX_ID) BOX_ID="$v" ;; BOX_OS) BOX_OS="$v" ;; BOX_WORK) BOX_WORK="$v" ;;
      BOX_SETUP) BOX_SETUP="$v" ;; BOX_ENV) BOX_ENV="$v" ;; BOX_REMADE) BOX_REMADE="$v" ;;
      BOX_SIZE) BOX_SIZE="$v" ;; BOX_TREE) BOX_TREE="$v" ;;
    esac
  done < "$dir/box.env"
}

# pb <out> <err> <proofbox args>...: the one place box.sh runs proofbox, so a
# gone Sandbox is told from a failed command by one rule: exit 125 and the line
# `Sandbox <id> is gone`. <out> takes proofbox's stdout: stdout, stderr, null,
# keep (read into `got`), or a file the caller keeps. <err> takes its stderr:
# show (live on box.sh's stderr, a copy kept), keep (the copy only, read into
# `said`), or out (into the <out> file with no pipe, so nothing can stand in
# for proofbox's own code). Sets `rc`, `why` (the last stderr line), `gone`
# (that line when the Sandbox is gone, else empty), `said`, and `got`.
pb() {
  local out="$1" err="$2" copy keepf="" src
  shift 2
  copy="$(mktemp "$scratch/pb.XXXXXX")"; src="$copy"
  case "$out" in
    stdout) exec 3>&1 ;;
    stderr) exec 3>&2 ;;
    null) exec 3>/dev/null ;;
    keep) keepf="$(mktemp "$scratch/keep.XXXXXX")"; exec 3>"$keepf" ;;
    *) exec 3>"$out" ;;
  esac
  set +e
  case "$err" in
    show) { proofbox "$@" 2>&1 1>&3 3>&- | tee "$copy" 1>&2; rc=${PIPESTATUS[0]}; } ;;
    keep) proofbox "$@" 2>"$copy" 1>&3 3>&-; rc=$? ;;
    out) proofbox "$@" 1>&3 2>&1 3>&-; rc=$?; src="$out" ;;
  esac
  set -e
  exec 3>&-
  why="$(tail -n 1 "$src")"; said=""; got=""; gone=""
  [ "$err" != keep ] || said="$(cat "$copy")"
  [ -z "$keepf" ] || got="$(cat "$keepf")"
  if [ -n "${BOX_ID:-}" ] && [ "$rc" -eq 125 ] && grep -q "Sandbox $BOX_ID is gone" "$src"; then gone="$why"; fi
}

# git_folder <folder>: give a folder in no git repo a .git, and set `made` to
# it. mkdir fails on a .git someone else made first, so `made` is always ours to
# remove.
git_folder() {
  [ ! -e "$1/.git" ] || return 0
  command -v git >/dev/null || die "git is not installed"
  ! git -C "$1" rev-parse --git-dir >/dev/null 2>&1 || return 0
  mkdir "$1/.git" || die "could not make $1 a git folder for the upload"
  made="$1/.git"
  git init -q "$1" || die "could not make $1 a git folder for the upload"
}

# attempt <from> <log> <command>...: upload <from>, or the worktree when it is
# empty, then exec. Sets `gone` when the Sandbox is gone at either step;
# otherwise sets `rc` to the command's code. With <log> empty, the command's
# output reaches the caller live; with <log>, both its streams go to that file.
attempt() {
  local from="$1" log="$2"
  shift 2
  [ -z "$from" ] || git_folder "$from"
  pb null keep upload "$BOX_ID" "${from:-$BOX_WORK}"
  if [ -n "$made" ]; then rm -rf "$made"; made=""; fi
  [ -z "$gone" ] || return 0
  if [ "$rc" -ne 0 ]; then
    [ -z "$said" ] || printf '%s\n' "$said" >&2
    die "${why:-proofbox upload failed}"
  fi
  if [ -n "$from" ]; then BOX_TREE=base; else BOX_TREE=branch; fi
  save
  if [ -n "$log" ]; then pb "$log" out exec "$BOX_ID" -- "$@"
  else pb stdout show exec "$BOX_ID" -- "$@"; fi
}

# in_box <from> <log> <command>...: attempt, and when the Sandbox is gone make
# it again once and attempt again. Sets `rc`; a Sandbox gone twice is a stop.
in_box() {
  local old was
  attempt "$@"
  [ -n "$gone" ] || return 0
  old="$gone"; was="$BOX_ID"
  BOX_REMADE=$((BOX_REMADE + 1))
  create
  printf 'Sandbox %s is gone; made %s from its Snapshot\n' "$was" "$BOX_ID" >&2
  attempt "$@"
  [ -n "$gone" ] || return 0
  die "$old"
}

# bare <command>...: one exec with no upload and no remake. An upload would put
# the branch over the base the before shots run, and a new Sandbox has no app
# to wait for or stop. The output goes to stderr, so stdout keeps only
# box.sh's own KEY=value lines. Sets `rc`, and `gone` when proofbox says the
# Sandbox is gone.
bare() { pb stderr show exec "$BOX_ID" -- "$@"; }

# group_argv <pid file> <log file> <command>: set `gcmd` to a launch of the
# command in its own process group, with the group's id in <pid file>. A Run
# line such as `pnpm build && pnpm preview` runs its server under an outer sh,
# and a kill of that sh alone leaves the server on its port. Linux's sh turns
# `set -m` off with no terminal, and macOS has no setsid. The command goes in
# as $1, never pasted into the script, so its quotes need no escape.
group_argv() {
  if [ "$BOX_OS" = macos ]; then
    gcmd=(sh -c "set -m; sh -c \"\$1\" >$2 2>&1 & echo \$! >$1" sh "$3")
  else
    gcmd=(setsid -w sh -c "sh -c \"\$1\" >$2 2>&1 & echo \$\$ >$1" sh "$3")
  fi
}

# group_stop <pid file> <limit>: TERM the group whose id is in <pid file>, wait
# up to <limit> s for it to end, then KILL it. No pid file: nothing to stop. A
# group that already ended is no failure: kill says `No such process`, in dash
# and bash alike. A pid file that cannot be read, or any other kill error, is
# shown on stderr and sets rc 1; stop and close then stop with it.
group_stop() {
  bare sh -c '[ -e "$1" ] || exit 0; g=$(cat "$1") || exit 1; k() { e=$(kill "$1" -"$g" 2>&1) || case "$e" in *"No such process"*) ;; *) printf "%s\n" "$e" >&2; exit 1 ;; esac; }; k -TERM; i=0; while kill -0 -"$g" 2>/dev/null && [ $i -lt "$2" ]; do i=$((i+1)); sleep 1; done; kill -0 -"$g" 2>/dev/null || exit 0; k -KILL' sh "$1" "$2"
}

# gone_ok: a gone Sandbox has no app to stop, so say it and exit 0.
gone_ok() {
  [ -n "$gone" ] || return 0
  printf '%s; nothing to stop\n' "$gone" >&2; exit 0
}

case "$verb" in
  up)
    [ $# -eq 4 ] || die_usage "$usage"
    dir="$1"; BOX_WORK="$2"; BOX_OS="$3"; slug="${4/\//-}"; BOX_REMADE=0
    case "$BOX_OS" in linux|macos) ;; *) die_usage "$usage" "os must be linux or macos, not $BOX_OS" ;; esac
    home="$HOME/.agents/proofbox/$slug"
    BOX_SETUP="$home/setup-$BOX_OS.sh"
    [ -f "$BOX_SETUP" ] || die "no setup script at $BOX_SETUP"
    BOX_ENV=""; [ ! -f "$home/app.env" ] || BOX_ENV="$home/app.env"
    BOX_SIZE=""; [ ! -f "$home/size" ] || BOX_SIZE="$(tr -d '[:space:]' < "$home/size")"
    # A Sandbox already in <proof-dir>, such as one Coding started for a
    # missing tool, is the run's Sandbox: keep it.
    if [ -f "$dir/box.env" ]; then load; printf 'SANDBOX=%s\n' "$BOX_ID"; exit 0; fi
    mkdir -p "$dir"
    create
    printf 'SANDBOX=%s\n' "$BOX_ID"
    ;;
  run)
    [ $# -ge 1 ] || die_usage "$usage"
    dir="$1"; shift; from=""
    if [ "${1:-}" = "--from" ]; then
      [ -d "${2:-}" ] || die_usage "$usage" "--from needs a folder"
      from="$2"; shift 2
    fi
    [ "${1:-}" = "--" ] && [ $# -ge 2 ] || die_usage "$usage"
    shift
    load
    in_box "$from" "" "$@"
    exit "$rc"
    ;;
  start)
    [ $# -ge 1 ] || die_usage "$usage"
    dir="$1"; shift; from=""; url=""
    while :; do
      case "${1:-}" in
        --from) [ -d "${2:-}" ] || die_usage "$usage" "--from needs a folder"; from="$2"; shift 2 ;;
        --url) [ -n "${2:-}" ] || die_usage "$usage" "--url needs a URL"; url="$2"; shift 2 ;;
        *) break ;;
      esac
    done
    [ "${1:-}" = "--" ] && [ $# -ge 2 ] || die_usage "$usage"
    shift
    load
    group_argv /tmp/app.pid /tmp/app.log "$*"
    in_box "$from" "" "${gcmd[@]}"
    [ "$rc" -eq 0 ] || die "the app did not start: exit $rc"
    printf 'TREE=%s\nSANDBOX=%s\n' "$BOX_TREE" "$BOX_ID"
    [ -n "$url" ] || exit 0
    bare sh -c 'for i in $(seq 60); do curl -fsS -o /dev/null "$1" && exit 0; sleep 2; done; exit 1' sh "$url"
    [ "$rc" -ne 0 ] || exit 0
    [ -z "$gone" ] || die "$gone"
    bare tail -n 50 /tmp/app.log
    # A slow app may still hold the port; the next start needs it free.
    group_stop /tmp/app.pid 30
    die "$url did not answer in 120 s; the app log's last lines are above"
    ;;
  stop)
    [ $# -ge 1 ] || die_usage "$usage"
    dir="$1"; shift; url=""
    if [ "${1:-}" = "--url" ]; then
      [ -n "${2:-}" ] || die_usage "$usage" "--url needs a URL"
      url="$2"; shift 2
    fi
    [ $# -eq 0 ] || die_usage "$usage"
    load
    group_stop /tmp/app.pid 30
    gone_ok
    [ "$rc" -eq 0 ] || die "${why:-could not stop the app}"
    [ -n "$url" ] || exit 0
    bare sh -c 'for i in $(seq 30); do curl -s -o /dev/null "$1"; [ $? -eq 7 ] && exit 0; sleep 1; done; exit 1' sh "$url"
    gone_ok
    [ "$rc" -eq 0 ] || die "$url still answers after the app stopped"
    ;;
  open)
    [ $# -ge 3 ] && [ "$2" = "--" ] || die_usage "$usage"
    dir="$1"; shift 2
    load
    # proofbox runs an argument list with no shell, and the Work folder holds
    # only the repo, so the starter goes in as text, its path a separate word.
    bare sh -c 'mkdir -p "${2%/*}" && printf "%s\n" "$1" > "$2" && chmod +x "$2"' sh "$(cat "$here/walk-browser.cjs")" /tmp/pb-walk/walk-browser
    [ "$rc" -eq 0 ] || exit "$rc"
    group_argv /tmp/walk-open.pid /dev/null "export PATH=/tmp/pb-walk:\$PATH WALK_BROWSER_LOG=$walk_log; $*"
    bare "${gcmd[@]}"
    exit "$rc"
    ;;
  close)
    [ $# -eq 1 ] || { [ $# -eq 3 ] && [ "$2" = --out ]; } || die_usage "$usage"
    dir="$1"; out="${3:-}"
    load
    group_stop /tmp/walk-open.pid 10
    [ -z "$gone" ] || exit "$rc"
    stopped="$rc"; stop_why="$why"
    if [ -n "$out" ]; then
      beside "$out"
      pb "$t" keep exec "$BOX_ID" -- cat "$walk_log"
      if [ -n "$gone" ]; then
        [ -z "$said" ] || printf '%s\n' "$said" >&2
        exit 125
      fi
      # The walker fails the walk's console and request checks on this line,
      # so close still exits 0 and the walk goes on.
      if [ "$rc" -ne 0 ]; then
        printf 'missing: %s\n' "$walk_log" >"$t"
      elif [ ! -s "$t" ]; then
        printf 'none\n' >"$t"
      fi
      mv "$t" "$out"
    fi
    # The next video's browser starts a new log, so its file holds only its own lines.
    bare rm -f "$walk_log"
    [ -z "$gone" ] || exit "$rc"
    [ "$stopped" -eq 0 ] || die "${stop_why:-could not close the browser}"
    ;;
  fit)
    [ $# -eq 1 ] || { [ $# -eq 2 ] && [[ "$2" =~ ^[0-9]+,[0-9]+$ ]]; } || die_usage "$usage"
    dir="$1"; asked="${2:-}"
    load
    # Each measure prints: window bottom, free bottom, window right, screen
    # right; the macos one also the window height.
    if [ "$BOX_OS" = macos ]; then
      # The front app's first layer-0 window with alpha above 0: on a real
      # desktop the first layer-0 window can be an invisible helper. Cocoa
      # counts y from the bottom, so the free bottom is the screen height less
      # the visible frame's origin.
      measure='ObjC.import("AppKit"); ObjC.import("CoreGraphics"); const s = $.NSScreen.screens.objectAtIndex(0), f = s.frame, v = s.visibleFrame; const pid = $.NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier; const list = ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo($.kCGWindowListOptionOnScreenOnly | $.kCGWindowListExcludeDesktopElements, $.kCGNullWindowID))); const w = list.find(x => x.kCGWindowOwnerPID === pid && x.kCGWindowLayer === 0 && x.kCGWindowAlpha > 0); if (!w) throw new Error("no front window"); const b = w.kCGWindowBounds; [b.Y + b.Height, f.size.height - v.origin.y, b.X + b.Width, f.size.width, b.Height].map(Math.round).join(" ")'
      pb keep show exec "$BOX_ID" -- osascript -l JavaScript -e "$measure"
    else
      # The geometry goes in a variable first: eval of a failed command's empty
      # output succeeds, and an unset Y reads as 0, a window that seems to fit.
      measure='g=$(xdotool getactivewindow getwindowgeometry --shell) && eval "$g" && set -- $(xprop -root _NET_WORKAREA | sed "s/.*= //; s/,//g") && echo "$((Y + HEIGHT)) $(($2 + $4)) $((X + WIDTH)) $(($1 + $3))"'
      pb keep show exec "$BOX_ID" -- sh -c "$measure"
    fi
    [ -z "$gone" ] || exit 125
    read -r bottom area right edge height <<<"$got" || true
    if [ "$rc" -ne 0 ] || ! [[ "${bottom:-}" =~ ^[0-9]+$ && "${area:-}" =~ ^[0-9]+$ && "${right:-}" =~ ^[0-9]+$ && "${edge:-}" =~ ^[0-9]+$ ]] \
      || { [ "$BOX_OS" = macos ] && ! [[ "${height:-}" =~ ^[0-9]+$ ]]; }; then
      die "cannot measure the window: ${why:-no output}"
    fi
    tall=""
    if [ "$BOX_OS" = macos ]; then
      # macOS shrinks a window that is too tall until it stops at the Dock,
      # while the page keeps its height, so only the asked size tells a cut.
      [ -z "$asked" ] || [ "$height" -ge $((${asked#*,} + mac_bars)) ] || tall=1
    else
      [ "$bottom" -le "$area" ] || tall=1
    fi
    cut=""
    if [ -n "$tall" ]; then echo "TALL window bottom $bottom · screen bottom $area"; cut=1; fi
    if [ "$right" -gt "$edge" ]; then echo "WIDE window right $right · screen right $edge"; cut=1; fi
    [ -z "$cut" ] || exit 3
    echo "FIT window bottom $bottom · screen bottom $area"
    ;;
  gates)
    [ $# -ge 1 ] || die_usage "$usage"
    dir="$1"; shift; ci_wt=""; ci_base=""; on_local=(); not_run=(); no_saved=""
    mkdir -p "$dir"
    # --ci leaves to CI each Gate after -- that the PR's CI runs, read from
    # ci_wt.
    case "${1:-}" in
      --ci) [ -d "${2:-}" ] && [ -n "${3:-}" ] || die_usage "$usage" "--ci needs a worktree and a base"; ci_wt="$2"; ci_base="$3"; shift 3 ;;
    esac
    while [ $# -gt 0 ] && [ "$1" != -- ]; do
      case "$1" in
        --on-local) [ $# -ge 2 ] && [[ "$2" != *[$'\t\n']* ]] || die_usage "$usage"; on_local+=("$2"); shift 2 ;;
        --not-run) [ $# -ge 3 ] && [[ "$2$3" != *[$'\t\n']* ]] || die_usage "$usage"; not_run+=("$2" "$3"); shift 3 ;;
        --no-saved) no_saved=1; shift ;;
        *) die_usage "$usage" ;;
      esac
    done
    [ "${1:-}" = "--" ] || die_usage "$usage"
    shift
    if [ -n "$no_saved" ] || [ ${#on_local[@]} -ge 1 ] || [ ${#not_run[@]} -ge 1 ]; then
      beside "$dir/box-gates.txt"
      for cmd in ${on_local[@]+"${on_local[@]}"}; do printf 'on-local\t%s\n' "$cmd"; done > "$t"
      i=0; while [ "$i" -lt ${#not_run[@]} ]; do printf 'not-run\t%s\t%s\n' "${not_run[$i]}" "${not_run[$((i + 1))]}"; i=$((i + 2)); done >> "$t"
      mv "$t" "$dir/box-gates.txt"
    elif [ -f "$dir/box-gates.txt" ]; then
      while IFS=$'\t' read -r kind cmd why; do
        case "$kind" in on-local) on_local+=("$cmd") ;; not-run) not_run+=("$cmd" "$why") ;; esac
      done < "$dir/box-gates.txt"
    fi
    # Step 8 names every Gate of the plan after --, so a saved special Gate
    # takes the place of the same command there.
    kept=()
    for cmd in "$@"; do
      special=""
      for sp in ${on_local[@]+"${on_local[@]}"}; do [ "$sp" != "$cmd" ] || special=1; done
      i=0; while [ "$i" -lt ${#not_run[@]} ]; do [ "${not_run[$i]}" != "$cmd" ] || special=1; i=$((i + 2)); done
      [ -n "$special" ] || kept+=("$cmd")
    done
    set -- ${kept[@]+"${kept[@]}"}
    [ $# -ge 1 ] || [ ${#on_local[@]} -ge 1 ] || [ ${#not_run[@]} -ge 1 ] || die_usage "$usage"
    # covered[i] is the workflow file that runs that Gate on the PR, or
    # empty: first the Gates after --, then the --on-local Gates.
    covered=()
    if [ -n "$ci_wt" ] && { [ $# -ge 1 ] || [ ${#on_local[@]} -ge 1 ]; }; then
      cerr="$(mktemp "$scratch/cerr.XXXXXX")"
      cover_out="$(bash "$cover" "$ci_wt" "$ci_base" -- "$@" ${on_local[@]+"${on_local[@]}"} 2>"$cerr")" || die "$(tail -n 1 "$cerr")"
      while IFS= read -r v; do
        v="${v%% · *}"
        case "$v" in "ci "*) covered+=("${v#ci }") ;; *) covered+=("") ;; esac
      done <<<"$cover_out"
    fi
    # With --ci, a call where CI runs every Gate needs no Sandbox.
    sandbox_gates=0; i=0
    for cmd in "$@"; do [ -n "${covered[$i]:-}" ] || sandbox_gates=1; i=$((i + 1)); done
    work="$ci_wt"
    if [ -z "$ci_wt" ] || [ "$sandbox_gates" -eq 1 ]; then
      [ -f "$dir/box.env" ] || { printf 'needs a Sandbox: a Gate is left for it, and %s has none; run box.sh up, then gates again\n' "$dir" >&2; exit 4; }
      load; work="${ci_wt:-$BOX_WORK}"
    fi
    tmpd="${TMPDIR:-/tmp}"; logs="$(mktemp -d "${tmpd%/}/box-gates.XXXXXX")"
    sha="$(git -C "$work" rev-parse --short HEAD)"
    # checks.txt is moved into place whole, so a stop leaves the old one.
    beside "$dir/checks.txt"; tmp="$t"
    n=0; red=0; i=0

    # gate <command> <local|sandbox>: leave it to CI when covered[i] names a
    # workflow, else run it there and name it on stderr when it is red. Write
    # its line and move i on.
    gate() {
      local cmd="$1" where last miss log ci="${covered[$i]:-}"
      i=$((i + 1))
      if [ -n "$ci" ]; then
        printf '%s · %s · not run: CI runs it (%s)\n' "$cmd" "$sha" "$ci" >> "$tmp"
        return 0
      fi
      n=$((n + 1)); log="$logs/$n.log"
      if [ "$2" = sandbox ]; then
        where="sandbox"; in_box "" "$log" sh -c "$cmd"
      else
        where="local machine"; rc=0; (cd "$work" && sh -c "$cmd") >"$log" 2>&1 || rc=$?
      fi
      last="$(tr -d '\r' < "$log" | awk 'NF { l = $0 } END { print l }')"
      last="${last:-no output}"
      if [ "$rc" -eq 0 ]; then
        printf '%s · %s · %s (%s)\n' "$cmd" "$sha" "$last" "$where" >> "$tmp"
      else
        red=1
        printf '%s · %s · red, exit %s: %s (%s)\n' "$cmd" "$sha" "$rc" "$last" "$where" >> "$tmp"
        printf 'red: %s · exit %s · output %s\n' "$cmd" "$rc" "$log" >&2
        miss="$(grep -m 1 'not found' "$log" || true)"
        [ "$rc" -ne 127 ] || miss="${miss:-exit 127}"
        [ -z "$miss" ] || printf 'missing tool: %s · %s\n' "$cmd" "$miss" >&2
      fi
    }

    for cmd in "$@"; do gate "$cmd" sandbox; done
    for cmd in ${on_local[@]+"${on_local[@]}"}; do gate "$cmd" local; done
    set -- ${not_run[@]+"${not_run[@]}"}
    while [ $# -ge 2 ]; do
      printf '%s · %s · not run: %s\n' "$1" "$sha" "$2" >> "$tmp"; shift 2
    done
    [ ! -f "$dir/box-perf.txt" ] || cat "$dir/box-perf.txt" >> "$tmp"
    mv "$tmp" "$dir/checks.txt"
    printf 'logs: %s\n' "$logs" >&2
    [ "$red" -eq 0 ] || exit 3
    ;;
  perf)
    [ $# -eq 2 ] && [ -n "$2" ] && [[ "$2" != *$'\n'* ]] || die_usage "$usage"
    dir="$1"; new="$2"; old=""
    mkdir -p "$dir"
    [ ! -f "$dir/box-perf.txt" ] || old="$(cat "$dir/box-perf.txt")"
    # checks.txt goes first, and drops the new line too, so a run again after a
    # stop between the two writes ends in the same file.
    beside "$dir/checks.txt"
    if [ -f "$dir/checks.txt" ]; then
      while IFS= read -r l; do
        [ "$l" = "$old" ] || [ "$l" = "$new" ] || printf '%s\n' "$l"
      done < "$dir/checks.txt" > "$t"
    fi
    printf '%s\n' "$new" >> "$t"
    mv "$t" "$dir/checks.txt"
    beside "$dir/box-perf.txt"
    printf '%s\n' "$new" > "$t"
    mv "$t" "$dir/box-perf.txt"
    ;;
  down)
    [ $# -eq 1 ] || die_usage "$usage"
    dir="$1"
    [ -f "$dir/box.env" ] || { printf 'REMADE=0\n'; exit 0; }
    load
    pb null show delete "$BOX_ID"
    [ "$rc" -eq 0 ] || exit "$rc"
    rm -f "$dir/box.env"
    printf 'REMADE=%s\n' "$BOX_REMADE"
    ;;
  auth)
    [ $# -eq 1 ] || die_usage "$usage"
    case "$1" in linux|macos) ;; *) die_usage "$usage" "os must be linux or macos, not $1" ;; esac
    pb keep keep click --help
    grep -q -- '--mark' <<<"$got" || die "proofbox is too old: run proofbox update"
    command -v jq >/dev/null || die "jq is not installed: box.sh auth reads proofbox's login JSON with it"
    conf="$HOME/.config/proofbox/config"; provider=""
    [ ! -f "$conf" ] || provider="$(jq -r --arg k "$1" '.[$k] // empty' "$conf")"
    provider="${provider:-namespace}"
    pb keep keep auth status --json
    [ "$rc" -eq 0 ] || die "proofbox auth status failed"
    item="$(jq -r --arg p "$provider" 'map(select(.provider == $p))[0] // empty | [.login, (.env // "")] | @tsv' <<<"$got")" \
      || die "proofbox auth status --json printed no JSON"
    [ -n "$item" ] || die "proofbox auth status has no line for $provider"
    IFS=$'\t' read -r login env <<<"$item"
    case "$login" in
      ok|not-needed) printf 'PROVIDER=%s\n' "$provider" ;;
      none|expired) die "log in first: proofbox auth login $provider" ;;
      rejected) die "$env is set, but $provider did not accept it" ;;
      *) die "proofbox auth status: $provider login is $login" ;;
    esac
    ;;
esac
