#!/usr/bin/env bash
# orchestrate.sh: the orchestrator's check, and the one writer of a run's state file.
#
# Usage: orchestrate.sh start <owner/repo> --thread <thread-id> --skill <name> --name <words> --env <environment-id> --harness <name> <n>...
#        orchestrate.sh check <owner/repo> --thread <thread-id>
#        orchestrate.sh started <owner/repo> --thread <thread-id> <n> <stage> <thread-id> <link> [--model M --effort E]
#        orchestrate.sh started <owner/repo> --thread <thread-id> <n> <stage> --failed <why>
#        orchestrate.sh settled <owner/repo> --thread <thread-id> <thread-id> <run-id> [--kept <why>]
#        orchestrate.sh proposed <owner/repo> --thread <thread-id> <n> grill|triage|ship|ready-pr|task|close|cut|unsure [--size S]
#                                [--unknowns low|high <why> --stakes low|high <why>]
#        orchestrate.sh change <owner/repo> --thread <thread-id> add <n>... | remove <n>... | restart <n>
#                          | ship review|ready|merge <n>|all | use <n>|all [--model M] [--effort E]
#                          | answer <n>|all yes|skip|grill|triage|ship|ready-pr|task|close|cut [--size S]
#        orchestrate.sh timer <owner/repo> --thread <thread-id> --every <min> | pause | resume | stop
#        orchestrate.sh resume <owner/repo> --thread <thread-id> --env <environment-id> --harness <name> [--run <run-id>]
#        orchestrate.sh sync <owner/repo> --thread <thread-id>
#        orchestrate.sh close-epics <owner/repo> --thread <thread-id>
#        orchestrate.sh watch <owner/repo> --thread <thread-id> [--once [--token <t>] | --loop <run-dir> <token>]
#        orchestrate.sh place <owner/repo> --thread <thread-id> <n> <worktree> <branch>
#        orchestrate.sh judged <owner/repo> --thread <thread-id> <n> in|out|ask <why>
#        orchestrate.sh rated <owner/repo> --thread <thread-id> <n> --unknowns low|high <why> --stakes low|high <why>
#        orchestrate.sh rated <owner/repo> --thread <thread-id> <n> --failed <why>
#        orchestrate.sh catch-up <owner/repo> --thread <thread-id>
#        orchestrate.sh finish <owner/repo> --thread <thread-id>
#
# A run lives in ${ORCHESTRATE_HOME:-~/.config/ship-runs}/<owner>-<repo>/<run-id>/,
# outside every checkout, and holds one state.json: only what GitHub and T3
# do not hold. The thread-id after the repo is the thread the command is said
# in, and every command works on the Run that thread leads. A good check
# also writes board.json there, the board page's data, and start and resume
# copy the page in as board.html, so one folder serves both.
#
# check reads every issue of the set from GitHub and the threads from T3,
# asks the Router, core/route/router.sh, for each issue's stage and step,
# and the launcher, core/launch/line.sh, for each thread's line, and
# prints the threads to start. Each start
# is claimed in the state file before it is printed, so a second check never
# starts it again. It launches nothing: the agent starts each thread with
# T3's tools and records it with `started`. It also lists the unlabeled
# issues with no proposal yet; the agent proposes a route and a size for
# each and records them with `proposed`. Each issue row, and the line, say
# `changed` against what the last good check saw, so the timer can stay quiet.
# Each row also carries mark and action, who acts next and the one action,
# by the board's rule in next_jq, and link, the thread's link.
# It also finds each open PR with conflicts whose thread finished its turn,
# once per head; a watcher check claims it in the state file like a start and
# sends that thread `$ready-pr --here <pr-url>` itself, so the thread stays
# on the model it was started on. A send that fails keeps its
# claim and saves its error line as the conflict's failed, which the card
# shows.
# It lists each ticket to ship that has no Difficulty, the Router's rate,
# and starts nothing for it: the agent rates it and records that with
# `rated`, and the next check starts it at its level.
# And it lists each /grill or /triage thread that finished or failed, is not
# settled, and whose issue moved to a new stage; the agent settles or keeps it
# and records that with `settled`.
#
# watch starts the watcher, a background loop that runs one watcher check
# every few minutes, with no chat turn, and wakes the orchestrator thread
# only when the agent must act. watch --once is one watcher check: it reads
# the run as check does, claims no start, and records the check time, the
# conflicts it claimed, and the task turn's holders, so
# the agent's own check still claims the starts, joins the new issues, and
# marks what changed. It also fast-forwards the default branch of each main
# checkout the run works in, as sync does.
#
# close-epics closes, at the end of a done run, each epic of the run that is
# still open, since the done rule waits for its sub-issues to close.
#
# A ship-stack Run ends with its tickets as Layers of one Stack of PRs. A
# thread of it asks for its Place with place, which prints `BASE <branch>`
# once it pushed the branch as the new Top, or `MOVE <branch>` when the
# branch must move onto the Top first. judged records the orchestrator's
# judgment of a new issue, catch-up moves the Layer the Catch-up pass
# reached, and finish, after the user merged the Stack, closes the epics and
# syncs. The Stack's git work and GitHub calls are in stack.sh.
#
# A live run is running or paused; a repo holds any number, and a thread
# leads at most one. A stopped run goes on with resume; a done run is over.
#
# Exit 0: one JSON line on stdout for start, check, proposed, timer, and
# resume; one line of text per repo for sync and per epic for close-epics;
# nothing for started and change, but one line per label for change answer;
# one line for place, judged, and catch-up; and for finish, one `open <url>`
# line per PR not merged yet, or close-epics' and sync's lines. catch-up
# exits 1 when the Layer did not move, its line on stdout.
# Exit 1: something stopped us; the reason is the last line on stderr.
# Exit 64: a wrong command line, `stop: <why>` when there is one, then the
# usage, on stderr.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
core="$(dirname "$here")"
. "$core/route/labels.sh"
. "$core/github/gh.sh"
. "$core/die.sh"
. "$here/stack.sh"

usage="usage: orchestrate.sh start|check|started|settled|proposed|change|timer|resume|sync|close-epics|watch|place|judged|rated|catch-up|finish <owner/repo> --thread <thread-id> ..."
[ $# -ge 2 ] || die_usage "$usage"
cmd="$1"; slug="$2"; shift 2
[[ "$slug" =~ ^([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)$ ]] || die_usage "$usage" "the repo must be owner/repo, got: $slug"
owner="${BASH_REMATCH[1]}"; repo="${BASH_REMATCH[2]}"
[ "${1:-}" = --thread ] && [ -n "${2:-}" ] || die_usage "$usage" "say --thread <thread-id> after the repo"
thread="$2"; shift 2
home="${ORCHESTRATE_HOME:-$HOME/.config/ship-runs}"
runs="$home/$owner-$repo"

# in_t3: t3, the chat's t3 command, from the shared T3 lookup, which stops
# outside T3.
in_t3() { t3="$(bash "$core/subagents/t3-cli.sh")" || exit 1; }

# A ref names one issue in any repo: owner/repo#n. The state keys every issue
# by its ref, since a run can hold issues of several repos.
#
# to_refs($repo): a state from before refs, with $repo's bare numbers made
# refs. It changes only numbers and keys of digits, so a state that holds
# refs already passes through unchanged.
# shellcheck disable=SC2016 # the $ names are jq variables
to_refs_jq='def to_refs($repo):
  def r: if type == "number" then "\($repo)#\(.)" else . end;
  def rk: with_entries(if (.key | test("^[0-9]+$")) then .key = "\($repo)#\(.key)" else . end);
  def rec: if (.number != null and .ref == null) then (.ref = "\($repo)#\(.number)" | del(.number)) else . end;
  (if .set then .set |= map(r) else . end)
  | (if .removed then .removed |= map(r) else . end)
  | (if .made then .made |= map(r) else . end)
  | (if .task_turn then .task_turn |= map(r) else . end)
  | (if .threads then .threads |= map(rec) else . end)
  | (if .conflicts then .conflicts |= map(rec) else . end)
  | (if .proposals then .proposals |= rk else . end)
  | (if .ship then .ship |= rk else . end)
  | (if .use then .use |= rk else . end)
  | (if .seen.issues then .seen.issues |= rk else . end);'

# ref_label($home): how a person reads a ref: #n in the run repo, else repo#n.
# shellcheck disable=SC2016 # the $ names are jq variables
label_jq='def ref_label($home): split("#") as [$r, $n] | if $r == $home then "#\($n)" else "\($r | split("/")[1])#\($n)" end;'

# label_of <ref>: the ref's label in this run.
label_of() { jq -rn --arg r "$1" --arg h "$slug" "$label_jq"'$r | ref_label($h)'; }

# known_harness <name>: stop, before a run is made or changed, on a harness
# the Router has no model for: every later check would stop on it.
known_harness() { bash "$core/route/job-model.sh" "$1" ship >/dev/null || exit 1; }

# issue_url <ref>: the issue's page on GitHub.
issue_url() { printf 'https://github.com/%s/issues/%s' "${1%#*}" "${1##*#}"; }

# to_ref <word>: the ref an issue word names: n or #n in this repo,
# owner/repo#n, or repo#n, the one repo of that name among the run repo and
# the run's refs. GitHub reads a repo path in any case, so a repo the run
# already holds keeps the spelling the run holds it by.
to_ref() {
  local m
  if [[ "$1" =~ ^#?([0-9]+)$ ]]; then printf '%s#%s' "$slug" "${BASH_REMATCH[1]}"; return; fi
  if [[ "$1" =~ ^([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)#([0-9]+)$ ]]; then
    m="$(run_repo_named full "${BASH_REMATCH[1]}")"
    printf '%s#%s' "${m:-${BASH_REMATCH[1]}}" "${BASH_REMATCH[2]}"
  elif [[ "$1" =~ ^([A-Za-z0-9_.-]+)#([0-9]+)$ ]]; then
    m="$(run_repo_named name "${BASH_REMATCH[1]}")"
    [ -n "$m" ] || die "no single repo named ${BASH_REMATCH[1]} in this run; say owner/${BASH_REMATCH[1]}#${BASH_REMATCH[2]}"
    printf '%s#%s' "$m" "${BASH_REMATCH[2]}"
  else die_usage "$usage" "not an issue: $1; say #n, repo#n, or owner/repo#n"; fi
}

# run_repo_named full|name <word>: the one repo among the run repo and the
# run's refs whose owner/repo, or whose repo name, is the word in any case,
# or nothing.
run_repo_named() {
  jq -r --arg h "$slug" --arg how "$1" --arg w "$2" \
    '[$h, ((.set // []) + (.removed // []))[] | split("#")[0]] | unique
     | map(select((if $how == "full" then . else split("/")[1] end | ascii_downcase) == ($w | ascii_downcase)))
     | if length == 1 then .[0] else empty end' <<<"${S:-null}"
}

# led_run: the Run this thread leads: its live one, else its newest. A
# run-id is the UTC start time, so the newest sorts last. A thread that leads
# no Run stops before any lock, with the links of the repo's live Runs.
led_run() {
  local d mine live link lead="" newest="" links=""
  for d in "$runs"/*/; do
    [ -f "$d/state.json" ] || continue
    IFS=$'\t' read -r mine live link < <(jq -r --arg t "$thread" \
      '[.thread == $t, .status == "running" or .status == "paused", .link] | @tsv' "$d/state.json")
    if [ "$mine" = true ]; then
      newest="${d%/}"
      if [ "$live" = true ]; then lead="${d%/}"; fi
    fi
    if [ "$live" = true ]; then links="${links:+$links, }$link"; fi
  done
  run="${lead:-$newest}"
  [ -n "$run" ] || die "this thread leads no Run in $slug; live Runs: ${links:-none}"
  lock_run; S="$(jq -c "$to_refs_jq"'to_refs(.repo)' "$run/state.json")"
}

# take_lock <dir> <busy line>: a lock held until this script exits. mkdir
# is the atomic step; the pid inside lets a later command take over the lock
# of a process that died holding it. A holder that has not written its pid
# yet counts as alive.
take_lock() {
  local i pid
  for i in $(seq 600); do
    if mkdir "$1" 2>/dev/null; then
      echo $$ > "$1/pid"; locked+=("$1"); return
    fi
    pid="$(cat "$1/pid" 2>/dev/null || true)"
    if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then rm -rf "$1"; continue; fi
    sleep 0.2
  done
  die "$2"
}

# lock_run: the run's lock, so the watcher and the agent's commands never
# write state.json at once.
lock_run() { take_lock "$run/.lock" "the run of $slug is busy: another orchestrate.sh holds its lock"; }

# unlock: free every lock this process holds, before work that writes no state.
unlock() {
  [ "${#locked[@]}" -eq 0 ] || rm -rf "${locked[@]}"
  locked=()
}

# lock_claims: one lock for the checks of every run, of any repo, taken
# after the run's own. A check decides which issues this run owns from the
# other runs' saved files, so no other check may decide and save in between,
# or two runs could each start one issue.
lock_claims() { take_lock "$home/.claims.lock" "another run's check is busy: it holds the claims lock"; }

# put <file> <command>...: the command's output as <file>, written under a
# temp name next to it, then renamed into place, so a crash never leaves half
# a file.
put() {
  local file="$1" tmp
  shift
  tmp="$(mktemp "$(dirname "$file")/.$(basename "$file").XXXXXX")"; tmps+=("$tmp")
  "$@" > "$tmp"
  mv "$tmp" "$file"
}

# save [<board state> <obs>]: the whole state, then the board: whole with the
# Run read's value, else only its run part.
save() {
  put "$run/state.json" jq . <<<"$S"
  write_board "${1:-$S}" "${2:-}"
}

# copy_page: the board page into the run folder, by put, so a resume
# brings a newer page to an old run. The page names its run: serve.sh reuses
# a server that gives back the same bytes, so two runs' pages, of any repo, must differ.
# It names the run's skill too, for its resume line, even with no board.json to read.
copy_page() {
  put "$run/board.html" sed -e "s#<meta name=\"orchestrate-run\" content=\"\">#<meta name=\"orchestrate-run\" content=\"$slug/$(basename "$run")\">#" \
    -e "s#<meta name=\"orchestrate-skill\" content=\"\">#<meta name=\"orchestrate-skill\" content=\"$(jq -r .skill <<<"$S")\">#" \
    "$here/board.html"
}

fields='number title state body createdAt subIssues(first:100){nodes{number state repository{nameWithOwner}}} blockedBy(first:50){nodes{number state repository{nameWithOwner}}} closedByPullRequestsReferences(first:20,includeClosedPrs:false){nodes{number url state createdAt body mergeable headRefOid}}'

# read_issues <ref>...: one read_repo per repo, the run repo first, printed
# as one object keyed by ref. The run repo's read failing fails it, with the
# last error line in errf. Another repo's read failing gives each of its refs
# {error: <that line>}, so the rest of the run goes on.
read_issues() {
  local all="{}" rr r nums out err
  while IFS= read -r rr; do
    nums=()
    for r in "$@"; do [ "${r%#*}" = "$rr" ] || continue; nums+=("${r##*#}"); done
    if read_repo "$rr" "$fields" "${nums[@]}"; then
      all="$(jq -c --arg rr "$rr" --argjson all "$all" --args '. as $d
        | $all + ([$ARGS.positional[] | select(startswith($rr + "#")) | {key: ., value: $d[split("#")[1]]}] | from_entries)' "$@" <<<"$out")"
    elif [ "$rr" = "$slug" ]; then
      printf '%s\n' "$err" >"$errf"
      return 1
    else
      all="$(jq -c --arg rr "$rr" --arg e "$err" --argjson all "$all" --args '
        $all + ([$ARGS.positional[] | select(startswith($rr + "#")) | {key: ., value: {error: $e}}] | from_entries)' "$@" <<<"null")"
    fi
  done < <(printf '%s\n' "$@" | sed 's/#.*//' | awk -v h="$slug" '!s[$0]++ { if ($0 == h) print; else o = o $0 "\n" } END { printf "%s", o }')
  printf '%s\n' "$all"
}
# obsf holds the Run read's own stop line: inside it, read_issues and
# launch_for write their stderr to errf.
errf="$(mktemp)"; obsf="$(mktemp)"; locked=(); tmps=(); trap 'rm -f "$errf" "$obsf" ${tmps[@]+"${tmps[@]}"}; [ ${#locked[@]} -eq 0 ] || rm -rf "${locked[@]}"' EXIT

# chip <issue json> <stage> <saved chip>: the card's chip, the one place it
# is picked: the issue's kind, by issue_kind in labels.sh, and for a ticket
# its type, then ` · <size>` when it has a size label. The daily sweep drops
# a closed issue's labels from the Label store, so at stage done the chip the
# last check saved wins, unless it is unlabeled; with none, a done issue with
# no label shows its type alone. The type is type_of's, in labels.sh, else
# ticket.
chip() {
  local kind size type
  if [ "$2" = done ] && [ -n "$3" ] && [ "$3" != unlabeled ]; then echo "$3"; return; fi
  read -r kind size <<<"$(issue_kind "$1")"
  if [ "$kind" != ticket ] && { [ "$kind" != unlabeled ] || [ "$2" != done ]; }; then echo "$kind"; return; fi
  type="$(type_of "$1")"
  echo "${type:-ticket}${size:+ · $size}"
}

# The ship mode the user set for issue $n, or "" when the /ship thread picks it.
# shellcheck disable=SC2016 # the $ names are jq variables
ship_mode_jq='def ship_mode($n): .ship[$n] // .ship.default // "";'

# Failed Checks in a row before the user must act (ADR 0018).
fail_limit=3

# A check that read the run ends the failure streak and keeps its time.
# shellcheck disable=SC2016 # the $ names are jq variables
good_check_jq='def good_check($at): .timer.fails = 0 | .timer.alerted = false | .timer.why = null | .timer.checked_at = $at;'
ship_mode() { jq -r --arg n "$1" "$ship_mode_jq"' ship_mode($n)' <<<"$S"; }

# route_for <ref> <issue json> [<answer>]: the Router's line for the issue,
# with the harness the run is led from, the model and effort the user set, the
# level the run rated, and the answer: the one given, else the proposal's when
# it names a route. A ship answer goes with the proposal's size; one with no
# size counts as none.
route_for() {
  local flags=() model effort answer="${3:-}" size level
  # A run saved before runs kept their harness was led from Claude Code.
  flags+=(--harness "$(jq -r '.harness // "claude"' <<<"$S")")
  model="$(jq -r --arg r "$1" '.use[$r].model // .use.all.model // empty' <<<"$S")"
  effort="$(jq -r --arg r "$1" '.use[$r].effort // .use.all.effort // empty' <<<"$S")"
  [ -n "$answer" ] || answer="$(jq -r --arg r "$1" '(.proposals // {})[$r].answer // empty' <<<"$S")"
  one_of "$route_list" "$answer" || answer=""
  size="$(jq -r --arg r "$1" '(.proposals // {})[$r].size // empty' <<<"$S")"
  if [ "$answer" = ship ] && [ -z "$size" ]; then answer=""; fi
  [ -z "$model" ] || flags+=(--model "$model")
  [ -z "$effort" ] || flags+=(--effort "$effort")
  level="$(jq -r --arg r "$1" '(.ratings // {})[$r].level // empty' <<<"$S")"
  [ -z "$level" ] || flags+=(--difficulty "$level")
  [ -z "$answer" ] || flags+=(--answer "$answer")
  [ "$answer" != ship ] || flags+=(--size "$size")
  run_prs "$2" "$answer" | bash "$core/route/router.sh" "${flags[@]}"
}

# run_prs <issue json> [<answer>]: the issue with the PRs the Router counts,
# see docs/adr/0055-a-pr-counts-as-the-runs-by-its-createdat.md
run_prs() {
  jq -c --arg t "$(jq -r .started_at <<<"$S")" --arg a "${2:-}" '
    if $a == "ready-pr" or any(.closedByPullRequestsReferences.nodes[]; .state == "OPEN" and .createdAt < $t) then .
    else .closedByPullRequestsReferences.nodes |= map(select(.createdAt < $t)) end' <<<"$1"
}

# launch_for <ref> <route json>: the launch line for the route's step, with
# the ship mode the user set for a /ship thread, and ready mode for a
# /complete-task thread, so it waits for go. A ship-stack Run's /ship thread
# starts on the Top, and asks this script for its Place. Its stop line is
# left in errf.
launch_for() {
  local flags=() step mode pr top
  step="$(jq -r .step <<<"$2")"
  pr="$(jq -r '.pr // empty' <<<"$2")"
  if [ "$step" = ship ]; then
    mode="$(ship_mode "$1")"
    [ -z "$mode" ] || flags+=(--mode "$mode")
    if [ "$(jq -r .skill <<<"$S")" = ship-stack ]; then
      top="$(jq -r '.stack.layers | last | .branch // empty' <<<"$S")"
      [ -z "$top" ] || flags+=(on "$top")
      flags+=(--place "bash $here/orchestrate.sh place $slug --thread $(jq -r .thread <<<"$S") $1")
    fi
  elif [ "$step" = complete-task ]; then
    flags+=(--mode ready)
  fi
  [ -z "$pr" ] || flags+=(--pr "$pr")
  bash "$core/launch/line.sh" "$(issue_url "$1")" "$step" ${flags[@]+"${flags[@]}"} 2>"$errf"
}

# joins: a jq program on the issues just read, with the state as $S: the
# refs they bring that are neither in the set nor removed. A follow-up is
# a `#<n>:` line under `## Follow-ups` in the PR body, as pr-shape.md writes
# it, so it names an issue in the PR's repo; /capture puts no other link on
# the issue. An issue the read could not get brings none.
# shellcheck disable=SC2016 # the $ names are jq variables
followups_jq='
  def followups: split("\n") | reduce .[] as $l ({in: false, out: []};
    if ($l | test("^## ")) then .in = ($l | test("^## Follow-ups\\s*$"))
    elif .in and ($l | test("^\\s*(?:[-*]\\s+)?#[0-9]+:")) then .out += [$l | capture("#(?<n>[0-9]+):").n]
    else . end) | .out[];'
# shellcheck disable=SC2016 # the $ names are jq variables
joins="$followups_jq"'
  [ .[] | select(.error == null) | (.subIssues.nodes[] | select(.state == "OPEN") | "\(.repository.nameWithOwner)#\(.number)"),
          (.closedByPullRequestsReferences.nodes[] | (.url | capture("github\\.com/(?<r>[^/]+/[^/]+)/pull/").r) as $pr
           | .body // "" | followups | "\($pr)#\(.)") ]
  | reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end)
  | map(select(. as $x | ($S.set | index([$x]) | not) and ($S.removed | index([$x]) | not)))'

# thread_link <name> <thread-id>: the orchestrator thread's link, as T3 writes a
# thread's link once the thread has the title `🧭 <name>`.
thread_link() { printf '[🧭 %s](t3-thread://v1/%s)' "$1" "$2"; }

# The task turn: one task issue with a thread per machine. This part alone
# writes .task_turn and reads it from another run.
# Why: see docs/adr/0064-one-task-thread-per-machine-at-a-time.md
# shellcheck disable=SC2016 # the $ names are jq variables
turn_jq='def take_turn($holders): .task_turn = $holders; def free_turn($r): .task_turn = ((.task_turn // []) - [$r]);'

# run_repos: a jq def on the state: the distinct {repo, path} pairs the run
# works in, its own first, then each thread's that did not fail to launch. A
# thread from before threads named their folder has no path, and is in the
# run's own.
# shellcheck disable=SC2016 # the $ names are jq variables
run_repos_jq='def run_repos: [{repo, path}] + [.threads[] | select(.path != null and .status != "failed") | {repo, path}]
  | reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end);'

# turn_holders <stages>: the task issues of this run that hold the turn.
turn_holders() {
  jq -c --argjson st "$1" '. as $S | [.set[] | select($st[.] == "task") | . as $i
    | ([$S.threads[] | select(.ref == $i)] | last) as $r
    | select($r != null and $r.stage == "task" and ($r.status == "pending" or $r.status == "started"))]' <<<"$S"
}

# other_runs: what the other runs hold, from one pass over their state
# files, as {turn, owners}. `turn` is the ref of the first other run's task
# that holds the turn, or null. A run whose watcher is gone, as after a
# restart, holds no turn: no check of its own would ever free it. `owners`
# lists, per ref, each live run (running or paused) that holds it: its link,
# its start, and whether it has a thread for it that did not fail to launch.
# Another run's file that does not parse stops the check: the run it hides
# could hold an issue this run would take.
other_runs() {
  local f one pid turn="" owners="{}"
  while IFS= read -r -d '' f; do
    one="$(jq -c "$to_refs_jq"'to_refs(.repo)' "$f")" || die "$f does not parse as JSON; fix it or remove it, then run check again"
    if [ -z "$turn" ]; then
      read -r turn pid < <(jq -r 'select(.status == "running" and ((.task_turn // []) != []))
        | "\(.task_turn[0]) \(.timer.watcher.pid // "")"' <<<"$one") || turn=""
      watcher_alive "${pid:-}" || turn=""
    fi
    owners="$(jq -c --argjson o "$one" 'if ($o.status == "running" or $o.status == "paused") then
      reduce ($o.set // [])[] as $r (.; .[$r] += [{link: $o.link, started_at: $o.started_at, repo: $o.repo,
        has_thread: any(($o.threads // [])[]; .ref == $r and .status != "failed")}]) else . end' <<<"$owners")"
  done < <(find "$home" -mindepth 3 -maxdepth 3 -name state.json ! -path "$run/state.json" -print0 2>/dev/null | sort -z)
  jq -cn --arg turn "$turn" --argjson owners "$owners" '{turn: (if $turn == "" then null else $turn end), owners: $owners}'
}

# owner_jq: a jq def on other_runs' value, with this run's state as $S: the
# link of the other run that owns ref $r, or nothing. The run with a thread
# for it owns it; while none has one, the earliest-started run that holds it
# does, so two runs never both start it. Two runs started in the same second
# go by repo name.
# shellcheck disable=SC2016 # the $ names are jq variables
owner_jq='def owner_of($r): (.owners[$r] // []) as $o
  | ($o | map(select(.has_thread)) | first) as $t
  | if $t then $t.link
    elif any($S.threads[]; .ref == $r and .status != "failed") then empty
    else ($o | map(select([.started_at, .repo] < [$S.started_at, $S.repo])) | sort_by([.started_at, .repo]) | first | .link // empty) end;'

# run_part($limit): what the board shows of the run itself, from a state.
# shellcheck disable=SC2016 # the $ names are jq variables
board_run_jq='def run_part($limit): {repo, name, status, timer: {fails: (.timer.fails // 0), why: .timer.why,
  checked_at: .timer.checked_at, every: .timer.every, must_act: ((.timer.fails // 0) >= $limit)}};'

# next_jq: the one rule for who acts next on an issue and the one action,
# which the board's card and the check's row both show. Its defs read the
# state as $S, T3's threads as $ts, keyed by id, and the cards as $cards,
# keyed by ref, so a program binds them before it. owner names its rule's mark and action; next finds the issue's
# last thread record and its thread first. An epic is no card, so only the
# check's rows meet the epic rule.
# A `you` that no thread of the issue tells the user carries wake: true, so
# the watcher wakes the orchestrator thread for it: lone marks it when the
# issue has no thread, and a failed /ready-pr send always, since its thread
# never got the message. A row the user's own answer made, or one its thread
# shows, carries none.
# shellcheck disable=SC2016 # the $ names are jq variables
next_jq='
  def you($a): {mark: "you", action: $a};
  def agent($a): {mark: "agent", action: $a};
  def held($a): {mark: "blocked", action: $a};
  # quiet: the thread had no update for 10 minutes before this check, or T3
  # gave no time. T3 writes milliseconds, which fromdateiso8601 refuses.
  # Why 10 minutes: see docs/adr/0048-a-thread-quiet-for-10-minutes-reads-as-stopped.md
  def quiet($t): $t.updatedAt == null
    or (($S.timer.checked_at | fromdateiso8601) - ($t.updatedAt | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601) >= 600);
  # The first rule that holds names who has the ball and the one action.
  def owner($rec; $t):
    def lone($a): you($a) + (if $rec.thread == null then {wake: true} else {} end);
    (.prs | map(select(.state == "OPEN")) | first) as $pr
    | . as $i | (($S.conflicts // []) | map(select(.ref == $i.ref and .pr == $pr.number
        and .head == $cards[$i.ref].head and .failed != null)) | last) as $sf
    | if .stage == "done" then {mark: "done", action: "closed"}
      elif .stage == "epic" then held("done when its sub-issues close")
      elif .ask then lone(.ask)
      elif .stage == "unlabeled" and .answer == "cut" then you("Cut it with /file-epic")
      elif .blocked_by != [] then held((if $S.skill == "ship-stack" then "waits for a Place: " else "blocked by " end)
          + (.blocked_by | map(ref_label($S.repo)) | join(" ")))
      elif .rate then agent("rating its Difficulty")
      elif $rec.status == "failed" then lone("Launch failed: say restart \(.label)")
      elif $rec.status == "pending" then agent("starting /\($rec.command // .skill)\(if ($rec.mode // "") != "" then " --\($rec.mode)" else "" end)")
      elif $t.status == "waiting" then you("Answer the thread")
      elif $t.status == "failed" then you("Thread failed: open it, or say restart \(.label)")
      elif $t.status == "interrupted" then you("Thread interrupted: open it, or say restart \(.label)")
      elif $sf and $t.status != "running" then you("/ready-pr send failed: \($sf.failed)") + {wake: true}
      elif .wait then held("waits: \(.wait)")
      elif $pr and $t.status != "running" then lone("Merge PR #\($pr.number)")
      elif .stage == "waiting" then lone("Waits outside: say resume \(.label)")
      elif .stage == "task" and $rec.status == "started" and $t.status == "completed" then you("Open the thread: it waits for you")
      elif $t.status == "completed" and $rec.stage == .stage and quiet($t) then you("No change: say restart \(.label)")
      elif $t.status == "running" or ($t.status == "completed" and $rec.stage == .stage) then agent("/\($rec.command // .skill)\(if ($rec.mode // "") != "" then " --\($rec.mode)" else "" end)") + {since: $t.createdAt}
      elif .stage == "unlabeled" and .answer == "task" then you("Do the task, then close it")
      elif .stage == "unlabeled" and .answer == null and .proposal == null then agent("proposing a route")
      elif .stage == "unlabeled" and .answer == null then you("Answer the proposal" + ({grill: ": /grill", triage: ": /triage",
          ship: ": /ship", "ready-pr": ": /ready-pr", task: ": yours", close: ": close it", cut: ": cut it with /file-epic"}[.proposal] // ""))
      elif .stage == "unlabeled" and .answer == "close" then you("Close it")
      elif .stage == "unlabeled" and .answer == "skip" then held("skipped")
      elif $S.status == "paused" then held("paused: starts on resume")
      else held("starts at the next check") end;
  def next: .ref as $r | ([$S.threads[] | select(.ref == $r)] | last) as $rec
    | (if $rec.thread then $ts[$rec.thread] // {} else {} end) as $t | owner($rec; $t);'

# board: a jq program on null, with the state as $S and the check's rows as
# $rows, what only the board needs as $cards, keyed by ref, and T3's
# threads as $ts, keyed by id: the board page's data. An epic is no card: its sub-issues are.
# shellcheck disable=SC2016 # the $ names are jq variables
board='
  def column: if .stage == "done" then "done"
    elif any(.prs[]; .state == "OPEN") then "review"
    elif (.stage == "ticket" or .stage == "task" or .stage == "waiting" or .stage == "pr") then "build"
    else "shape" end;
  def rank($xs): . as $x | $xs | index([$x]);
  ($S | run_part($limit)) + {checked_at: $S.timer.checked_at,
   issues: [$rows | to_entries[] | .key as $i | .value | select(.stage != "epic")
     | .ref as $r
     | ([$S.threads[] | select(.ref == $r)] | last) as $rec
     | (if $rec.thread then $ts[$rec.thread] // {} else {} end) as $t
     | {number, ref, label, title, url, column: column,
        chip: $cards[$r].chip, since: null}
       + owner($rec; $t)
       + {thread: (if $rec.thread then {id: $rec.thread, url: "t3code://threads/\($S.env)/\($rec.thread)", status: $t.status} else null end),
          pr: (.prs | map(select(.state == "OPEN")) | first | if . then {number, url} else null end),
          blocked_by: (.blocked_by | map(ref_label($S.repo))), order: $i, stage, skill, model: $rec.model, effort: $rec.effort,
          journey: ([{at: $S.started_at, step: "joined"}]
            + [$S.threads[] | select(.ref == $r)
               | {at, stage, command, status: ((if .thread then $ts[.thread].status else null end) // .status),
                  thread_url: (if .thread then "t3code://threads/\($S.env)/\(.thread)" else null end)}]),
          removed: ($S.removed | index([$r]) != null), made: ($S.made // [] | index([$r]) != null),
          ship_mode: (if .stage == "ticket" then ($S | ship_mode($r)) else "" end)}]
   | sort_by((.column | rank(["shape", "build", "review", "done"])), (.mark | rank(["you", "agent", "blocked", "done"])), .order)
   | map(del(.order))}'

# write_board <state> [obs]: board.json in the run folder, by put, the one
# writer of it. The Run read reads it too, for the chips the last check saved. With the Run read's value, the whole board: its live and
# removed rows, its cards, and T3's threads. Without it, only the run part of
# the state, over the cards there: the run part follows every save, so the
# page never shows a status or a timer the state has left, and the cards
# change only on a good check.
write_board() {
  if [ -n "${2:-}" ]; then
    # shellcheck disable=SC2016 # the $ names are jq variables
    put "$run/board.json" jq -n --argjson S "$1" --argjson o "$2" --argjson limit "$fail_limit" \
      "$ship_mode_jq$board_run_jq$label_jq"'($o.rows + $o.gone_rows) as $rows | $o.cards as $cards | $o.statuses as $ts | '"$next_jq"'
      ('"$board"') + if $o.board_stack then {stack: $o.board_stack} else {} end'
  elif [ -f "$run/board.json" ]; then
    # shellcheck disable=SC2016 # the $ names are jq variables
    put "$run/board.json" jq --argjson S "$1" --argjson limit "$fail_limit" "$board_run_jq"'. + ($S | run_part($limit))' "$run/board.json"
  else
    # shellcheck disable=SC2016 # the $ names are jq variables
    put "$run/board.json" jq -n --argjson S "$1" --argjson limit "$fail_limit" "$board_run_jq"'$S | run_part($limit)'
  fi
}

# lead_free <run-dir>: stop when this thread leads a live Run other than
# <run-dir>, since a thread leads at most one.
lead_free() {
  local d
  for d in "$runs"/*/; do
    [ "${d%/}" != "$1" ] && [ -f "$d/state.json" ] || continue
    if jq -e --arg t "$thread" '.thread == $t and (.status == "running" or .status == "paused")' "$d/state.json" >/dev/null; then
      die "this thread leads the live Run $(jq -r .link "$d/state.json"); use another thread"
    fi
  done
}

cmd_start() {
  local skill="" name="" env="" harness="" refs=() a
  while [ $# -gt 0 ]; do
    case "$1" in
      --skill) skill="${2:-}"; shift 2 ;;
      --name) name="${2:-}"; shift 2 ;;
      --env) env="${2:-}"; shift 2 ;;
      --harness) harness="${2:-}"; shift 2 ;;
      -*) die_usage "usage: orchestrate.sh start <owner/repo> --thread <thread-id> --skill <name> --name <words> --env <environment-id> --harness <name> <n>..." "unexpected argument: $1" ;;
      *) a="$(to_ref "$1")" || exit; refs+=("$a"); shift ;;
    esac
  done
  [ -n "$skill" ] && [ -n "$name" ] && [ -n "$env" ] && [ -n "$harness" ] && [ "${#refs[@]}" -gt 0 ] \
    || die_usage "usage: orchestrate.sh start <owner/repo> --thread <thread-id> --skill <name> --name <words> --env <environment-id> --harness <name> <n>..."
  known_harness "$harness"
  in_t3
  lead_free ""
  local found path got
  got="$(read_issues "${refs[@]}")" || die "gh could not read the set: $(tail -1 "$errf")"
  [ "$(jq '[.[] | select(.state == "OPEN" or any(.subIssues.nodes[]; .state == "OPEN"))] | length' <<<"$got")" -gt 0 ] \
    || die "$name has no open issue"
  found="$(bash "$core/git/checkout.sh" main "$slug")" || exit 1
  path="${found#* MAIN=}"
  run="$runs/$(date -u +%Y%m%dT%H%M%SZ)"
  mkdir -p "$runs"; mkdir "$run" || die "a run of $slug started this second; try again"
  S="$(jq -n --arg repo "$slug" --arg skill "$skill" --arg name "$name" --arg env "$env" --arg harness "$harness" --arg thread "$thread" --arg link "$(thread_link "$name" "$thread")" --arg path "$path" \
    --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --argjson set "$(printf '%s\n' "${refs[@]}" | jq -Rcs 'split("\n") | map(select(. != "")) | reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end)')" \
    '{repo: $repo, skill: $skill, name: $name, env: $env, harness: $harness, thread: $thread, link: $link, path: $path, started_at: $at, status: "running",
      set: $set, removed: [], made: [], ship: {}, use: {}, proposals: {},
      threads: [], timer: {every: 5, fails: 0}}
    + if $skill == "ship-stack" then {ship: {default: "ready"},
        stack: {layers: [], judging: {}, repairs: {}, why: {}, link: {}, pass: null, commented: []}} else {} end')"
  local left_out="[]" why
  if [ "$skill" = ship-stack ]; then
    for a in "${refs[@]}"; do
      why="$(stack_left_why "$a" "$(jq -c --arg r "$a" '.[$r]' <<<"$got")")"
      [ -n "$why" ] || continue
      S="$(jq -c --arg r "$a" --arg w "$why" '.set -= [$r] | .removed += [$r] | .stack.why[$r] = $w' <<<"$S")"
      left_out="$(jq -c --arg r "$a" --arg w "$why" '. + [{ref: $r, why: $w}]' <<<"$left_out")"
    done
  fi
  save
  copy_page
  jq -cn --arg run "$run" --argjson set "$(jq -c .set <<<"$S")" --arg skill "$skill" --argjson l "$left_out" \
    '{run: $run, set: $set} + if $skill == "ship-stack" then {left_out: $l} else {} end'
}

# observe: the Run read: the run as it is now, from the state in S, GitHub,
# and T3, for check and for a watcher check, so the two never read a run two
# ways. Its callers run it in a subshell with set -e on, so nothing it sets
# reaches them. It prints one JSON value: state, S with the issues it joins;
# joined, statuses, starts, claims, sends, sent, rows, gone_rows, cards,
# propose, settles, done, holders, and task_turn; and for a ship-stack Run
# judge, the issues that wait for a judgment, left, the ones this read left
# out, layer_prs, each Layer's PR, catch_up, the Layer due to catch up, or
# null, and board_stack, the board's Stack part. A read that fails stops it,
# with the reason as the last line on stderr.
observe() {
  # The set first, then each round of issues it brings: the open sub-issues
  # of an issue in it, and the follow-ups a PR that closes one lists.
  local got todo new t3list issues joined statuses step stack=false layer_prs="{}" left="[]" followups="[]"
  issues="{}"; joined="[]"
  # A proposal that names a route no longer on the list, as `xxl` before cut
  # replaced it, is dropped, so its issue is proposed again.
  S="$(jq -c --arg l "$route_list" '($l | split("|")) as $ok | if .proposals then
    .proposals |= with_entries(select(
      (.value.route | . == null or . == "unsure" or IN($ok[]))
      and (.value.answer | . == null or . == "skip" or IN($ok[])))) else . end' <<<"$S")"
  # A ship-stack Run joins no issue by itself: each new one, and each
  # follow-up a Layer's PR lists, waits for the orchestrator's judgment.
  if [ "$(jq -r .skill <<<"$S")" = ship-stack ]; then
    stack=true
    layer_prs="$(stack_prs)"
    run_step step stack_link "$layer_prs"
    run_step step stack_comment "$layer_prs"
    followups="$(jq -c --arg h "$slug" "$followups_jq"'[.[] | select(. != null) | .body // "" | followups | "\($h)#\(.)"]' <<<"$layer_prs")"
  fi
  todo="$(jq -c .set <<<"$S")"
  while [ "$todo" != "[]" ]; do
    # shellcheck disable=SC2046 # one word per number
    got="$(read_issues $(jq -r '.[]' <<<"$todo"))" || die "$(tail -1 "$errf")"
    issues="$(jq -c --argjson g "$got" '. + $g' <<<"$issues")"
    new="$(jq -c --argjson S "$S" "$joins" <<<"$got")"
    if [ "$stack" = true ]; then
      run_step step stack_judge "$(jq -c --argjson S "$S" --argjson f "$followups" '. + $f
        | reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end)
        | map(select(. as $x | ($S.set | index([$x]) | not) and ($S.removed | index([$x]) | not) and ($S.stack.judging | has($x) | not)))' <<<"$new")" \
        "$issues" "$layer_prs"
      left="$(jq -c --argjson s "$step" '. + $s.left' <<<"$left")"
      new="[]"; followups="[]"
    fi
    S="$(jq -c --argjson new "$new" '.set += $new | .made = (.made // []) + $new' <<<"$S")"
    joined="$(jq -c --argjson new "$new" '. + $new' <<<"$joined")"
    todo="$new"
  done
  # The removed issues too, for the board alone: they never start or join,
  # so a failed read, or one deleted since, only leaves their cards out.
  if [ "$(jq '.removed | length' <<<"$S")" -gt 0 ]; then
    # shellcheck disable=SC2046 # one word per number
    got="$(read_issues $(jq -r '.removed[]' <<<"$S"))" || got="{}"
    issues="$(jq -c --argjson g "$got" '. + ($g | with_entries(select(.value != null and .value.error == null)))' <<<"$issues")"
  fi
  local p one
  t3list="[]"
  while IFS= read -r p; do
    one="$("$t3" thread list --project "$p" --json 2>"$errf")" || die "$(tail -1 "$errf")"
    t3list="$(jq -c --argjson one "$one" '. + $one' <<<"$t3list")"
  done < <(jq -r "$run_repos_jq"'run_repos[].path' <<<"$S")
  statuses="$(jq -c 'map({key: .threadId, value: {status, createdAt, updatedAt, settled, run: .latestRunId}}) | from_entries' <<<"$t3list")"

  local r j st sk free blocked rec prop line wait ask own gone row conf owners others stages turn route routes item rc prs
  local starts rows claims cards saved gone_rows sends sent holders task_turn done propose settles rate
  starts="[]"; rate="[]"; rows="[]"; claims="[]"; cards="{}"; gone_rows="[]"; sends="[]"; sent="[]"
  saved="{}"
  [ ! -f "$run/board.json" ] || saved="$(jq -c '[.issues[]? | {key: .ref, value: .chip}] | from_entries' "$run/board.json")"
  stages="{}"; routes="{}"
  while IFS= read -r r; do
    j="$(jq -c --arg r "$r" '.[$r]' <<<"$issues")"
    [ "$j" != null ] || continue
    if jq -e .error <<<"$j" >/dev/null; then st=unread
    else
      route="$(route_for "$r" "$j")"
      routes="$(jq -c --arg r "$r" --argjson x "$route" '.[$r] = $x' <<<"$routes")"
      st="$(jq -r .stage <<<"$route")"
    fi
    stages="$(jq -c --arg r "$r" --arg s "$st" '.[$r] = $s' <<<"$stages")"
  done < <(jq -r '.set[], .removed[]' <<<"$S")
  holders="$(turn_holders "$stages")"
  turn="$(jq -r 'if . == [] then empty else .[0] end' <<<"$holders")"
  others="$(other_runs)"
  [ -n "$turn" ] || turn="$(jq -r '.turn // empty' <<<"$others")"
  task_turn="$holders"
  # owners: each PR's owner, the first issue in set order that it closes,
  # keyed by the PR's URL, since two repos can each have a PR #9. A
  # shared PR's conflict goes only to its owner's thread, so no two threads
  # rebase one branch, even when the owner's thread is busy or just starting.
  owners="$(jq -c --argjson set "$(jq -c .set <<<"$S")" \
    '. as $is | [$set[] | . as $i | $is[$i] // empty | select(.error == null)
      | .closedByPullRequestsReferences.nodes[] | {key: .url, value: $i}] | reverse | from_entries' <<<"$issues")"
  while IFS= read -r r; do
    gone="$(jq --arg r "$r" '.removed | index([$r]) != null' <<<"$S")"
    j="$(jq -c --arg r "$r" '.[$r]' <<<"$issues")"
    [ "$gone" = false ] || [ "$j" != null ] || continue
    st="$(jq -r --arg r "$r" '.[$r]' <<<"$stages")"
    rec="$(jq -c --arg r "$r" '[.threads[] | select(.ref == $r)] | last' <<<"$S")"
    # An issue its repo would not give: the user must settle it, and it
    # starts nothing until a check reads it.
    if [ "$st" = unread ]; then
      row="$(jq -cn --arg r "$r" --arg label "$(label_of "$r")" --arg url "$(issue_url "$r")" \
        --arg ask "could not read ${r%#*}: $(jq -r .error <<<"$j")" --argjson rec "$rec" --argjson ts "$statuses" \
        '{ref: $r, number: ($r | split("#")[1] | tonumber), repo: ($r | split("#")[0]), label: $label, url: $url,
          title: $label, stage: "unread", free: false, blocked_by: [], skill: null,
          thread: $rec.thread, thread_status: (if $rec.thread then $ts[$rec.thread].status else null end),
          claim: $rec.status, why: $rec.why, prs: [], proposal: null, answer: null, link: $rec.link, ask: $ask}')"
      rows="$(jq -c --argjson r "$row" '. + [$r]' <<<"$rows")"
      continue
    fi
    # The stage stays unlabeled; the user's answer only picks the skill.
    route="$(jq -c --arg r "$r" '.[$r]' <<<"$routes")"
    sk="$(jq -r '.step // empty' <<<"$route")"
    # In a ship-stack Run a blocker with its Place frees the ticket: it
    # starts on the Top. A held blocker gets no Place here, so it waits.
    blocked="$(jq -c --argjson S "$S" '[.blockedBy.nodes[] | select(.state == "OPEN") | "\(.repository.nameWithOwner)#\(.number)"
      | select(. as $b | $S.skill != "ship-stack" or ($S.stack.layers | any(.ref == $b) | not))]' <<<"$j")"
    if [ "$blocked" = "[]" ]; then free=true; else free=false; fi
    # A run started before proposals existed has no key; it reads as none.
    prop="$(jq -c --arg r "$r" '(.proposals // {})[$r]' <<<"$S")"
    line=""; wait=""; ask=""; rates=false
    own="$(jq -r --argjson S "$S" --arg r "$r" "$owner_jq"'owner_of($r)' <<<"$others")"
    [ "$gone" = false ] || wait="removed from the set"
    [ "$gone" = true ] || [ -z "$own" ] || wait="owned by $own"
    # A step that should run and cannot: two open PRs, or a ready-pr answer
    # with none.
    if [ -z "$wait" ] && [ "$(jq -r .stop <<<"$route")" = true ]; then wait="$(jq -r .reason <<<"$route")"; fi
    if [ "$gone" = false ] && [ -z "$own" ] && [ -n "$sk" ] && [ "$free" = true ] && [ "$(jq -r .status <<<"$S")" = running ] \
       && [ "$(jq --arg r "$r" --arg s "$st" '[.threads[] | select(.ref == $r and .stage == $s)] | length' <<<"$S")" -eq 0 ]; then
      if [ "$st" = task ] && [ -n "$turn" ]; then
        wait="waits for the task turn: $turn"
      elif [ "$(jq -r '.rate // false' <<<"$route")" = true ] \
         && [ "$(jq --arg r "$r" '(.ratings // {}) | has($r)' <<<"$S")" = false ]; then
        # An unrated ticket waits for its rating, so its thread starts once,
        # at its level.
        rates=true
        rate="$(jq -c --arg r "$r" --arg label "$(label_of "$r")" --argjson j "$j" '. + [{ref: $r, label: $label, title: $j.title}]' <<<"$rate")"
      else
        # A stop is this issue's alone, and it waits.
        rc=0; line="$(launch_for "$r" "$route")" || rc=$?
        if [ "$rc" -ne 0 ]; then
          wait="$(sed -n 's/^stop: //p' "$errf" | tail -1)"; line=""
          # The repo is not on this machine: only the user can clone it.
          [ "$rc" -ne 3 ] || { ask="$wait"; wait=""; }
        elif [ "$st" = task ]; then
          turn="$r"; task_turn="$(jq -c --arg r "$r" '. + [$r]' <<<"$task_turn")"
        fi
      fi
    fi
    if [ -n "$line" ]; then
      item="$(jq -cn --argjson l "$line" --argjson x "$route" --argjson j "$j" --arg st "$st" --arg r "$r" --arg label "$(label_of "$r")" \
        '{ref: $r, stage: $st, label: $label, number: $j.number, title: $j.title} + ($l | {command, mode})
         + {model: $x.model, model_from: $x.model_from, effort: $x.effort, effort_from: $x.effort_from, reason: $x.reason, pr: $x.pr}
         + ($l | del(.command, .mode)) + {thread_title: "#\($j.number) \($j.title)", fallback: $x.fallback}')"
      starts="$(jq -c --argjson i "$item" '. + [$i]' <<<"$starts")"
      claims="$(jq -c --arg r "$r" --arg st "$st" --argjson l "$item" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
        '. + [{ref: $r, repo: ($r | split("#")[0]), path: $l.path, stage: $st, thread: null, link: null, status: "pending", why: null,
               at: $at, command: $l.command, mode: $l.mode, model: $l.model, effort: $l.effort}]' <<<"$claims")"
    fi
    # A conflict goes back to the thread that works on the issue, and only
    # once that thread finished its turn: a running thread is mid-turn, and a
    # waiting one waits on the user (ADR 0013, ADR 0015). An issue that starts
    # a thread now leaves the conflict to it. One PR per thread per check.
    if [ "$gone" = false ] && [ -z "$line" ] && [ "$(jq -r .status <<<"$S")" = running ] \
       && [ "$(jq -r '.status // ""' <<<"$rec")" = started ] \
       && [ "$(jq -r --argjson ts "$statuses" 'if .thread then $ts[.thread].status // "" else "" end' <<<"$rec")" = completed ]; then
      # A Layer's PR is its own ticket's, and its fix moves no Layer above:
      # the Run catches those up at its end.
      conf="$(jq -c --argjson S "$S" --argjson rec "$rec" --argjson owners "$owners" --arg label "$(label_of "$r")" \
        --argjson stack "$stack" --argjson lp "$(jq -c --arg r "$r" '.[$r]' <<<"$layer_prs")" '
        [if $stack then ($lp // empty) else .closedByPullRequestsReferences.nodes[] end
         | select(.state == "OPEN" and .mergeable == "CONFLICTING")
         | . as $p | select(($S.conflicts // []) | any(.pr == $p.number and .head == $p.headRefOid) | not)
         | select($stack or $owners[$p.url] == $rec.ref)
         | {ref: $rec.ref, label: $label, pr: .number, url, head: .headRefOid, thread: $rec.thread, link: $rec.link}][:1]' <<<"$j")"
      sends="$(jq -c --argjson c "$conf" '. + $c' <<<"$sends")"
      sent="$(jq -c --argjson c "$conf" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
        '. + [$c[] | {ref, pr, head, thread, at: $at}]' <<<"$sent")"
    fi
    # The head goes in the card, not the row: a row change posts a chat line,
    # and a push to a PR must not.
    # A Layer above the bottom closes no issue on GitHub, so its PR comes
    # from layer_prs; it leads, since it is the one the ticket works in.
    prs="$(jq -c --argjson lp "$(jq -c --arg r "$r" '.[$r]' <<<"$layer_prs")" \
      '[($lp // empty), .closedByPullRequestsReferences.nodes[]] | reduce .[] as $p ([]; if any(.[]; .url == $p.url) then . else . + [$p] end)' <<<"$j")"
    cards="$(jq -c --arg r "$r" --arg chip "$(chip "$j" "$st" "$(jq -r --arg r "$r" '.[$r] // empty' <<<"$saved")")" --argjson prs "$prs" \
      '.[$r] = {chip: $chip, head: ([$prs[] | select(.state == "OPEN")] | first | .headRefOid // null)}' <<<"$cards")"
    row="$(jq -cn --argjson j "$j" --arg st "$st" --arg sk "$sk" --argjson free "$free" --argjson b "$blocked" \
      --argjson rec "$rec" --argjson ts "$statuses" --arg wait "$wait" --arg ask "$ask" --argjson prop "$prop" \
      --arg r "$r" --arg label "$(label_of "$r")" --arg url "$(issue_url "$r")" --argjson prs "$prs" --argjson rates "$rates" \
      '{ref: $r, number: $j.number, repo: ($r | split("#")[0]), label: $label, url: $url,
             title: $j.title, stage: $st, free: $free, blocked_by: $b,
             skill: (if $sk == "" then null else $sk end),
             thread: $rec.thread, thread_status: (if $rec.thread then $ts[$rec.thread].status else null end),
             claim: $rec.status, why: $rec.why,
             prs: [$prs[] | {number, url, state}],
             proposal: $prop.route, answer: $prop.answer, link: $rec.link}
           + (if $wait == "" then {} else {wait: $wait} end) + (if $ask == "" then {} else {ask: $ask} end)
           + (if $rates then {rate: true} else {} end)')"
    if [ "$gone" = true ]; then gone_rows="$(jq -c --argjson r "$row" '. + [$r]' <<<"$gone_rows")"
    else rows="$(jq -c --argjson r "$row" '. + [$r]' <<<"$rows")"; fi
  done < <(jq -r '.set[], .removed[]' <<<"$S")

  # Done: every issue closed, an epic once its sub-issues are, and no PR
  # that closes one still open. An open sub-issue that is an epic of the run
  # counts once its own sub-issues are, since nothing but close-epics closes
  # it. close-epics closes such an epic once the run is done.
  done="$(jq --argjson rows "$rows" --argjson is "$issues" '
    [$rows[] | select(.stage == "epic") | .ref] as $epics
    | def ready($r): all($is[$r].subIssues.nodes[];
        .state == "CLOSED" or ("\(.repository.nameWithOwner)#\(.number)" as $c | ($epics | index([$c])) != null and ready($c)));
    $rows != [] and all($rows[];
      (.stage == "done" or (.stage == "epic" and ready(.ref)))
      and all(.prs[]; .state != "OPEN"))' <<<"null")"
  # propose: the unlabeled issues with no proposal yet, and those answered
  # ship with no size, as a run saved them before a ship answer needed one.
  propose="$(jq -c --argjson rows "$rows" '. as $S | [$rows[] | select(.stage == "unlabeled"
    and (($S.proposals // {})[.ref] | . == null or (.answer == "ship" and .size == null))) | .ref]' <<<"$S")"
  # settles: the /grill and /triage threads whose issue moved to a new stage,
  # once they finished or failed, while T3 shows them not settled. A thread
  # the run settled stays the user's after that; one it kept waits for a new
  # turn. A removed issue has no row, so its threads are left out.
  settles="$(jq -c --argjson rows "$rows" --argjson ts "$statuses" '
    if .status != "running" then [] else
    [.threads[] | select(.status == "started" and .thread != null and (.command == "grill" or .command == "triage"))
     | . as $r | ($ts[$r.thread] // {}) as $t
     | ($rows[] | select(.ref == $r.ref)) as $row | $row.stage as $now
     | select($now != $r.stage and ($t.status == "completed" or $t.status == "failed") and ($t.settled // false) == false
         and ($r.settle.verdict // "") != "settled"
         and (($r.settle.verdict // "") != "kept" or $r.settle.run != $t.run))
     | {ref, label: $row.label, stage, command, thread, link, status: $t.status, run: $t.run, now: $now}] end' <<<"$S")"
  local catch_up=null board_stack=null
  if [ "$stack" = true ]; then
    run_step step stack_on
    run_step step stack_pass "$stages" "$statuses" "$layer_prs" "$sent"
    catch_up="$(jq -c .catch_up <<<"$step")"
    sends="$(jq -c --argjson s "$step" '. + $s.sends' <<<"$sends")"
    sent="$(jq -c --argjson s "$step" '. + $s.sent' <<<"$sent")"
    # A ship-stack Run is done when the pass has passed every Layer: its PRs
    # stay open, for the user to merge.
    if stack_built "$stages" "$statuses" "$layer_prs" && jq -e '.stack.pass != null and .stack.pass.at == (.stack.layers | length)' <<<"$S" >/dev/null; then done=true; else done=false; fi
    board_stack="$(stack_board "$rows" "$gone_rows" "$layer_prs" "$statuses" "$sends")"
  fi
  local judge
  judge="$(jq -c '[(.stack.judging // {}) | to_entries[] | select(.value.asked == null) | {ref: .key} + (.value | {label, title, sub_of, lines, in_diff, layer_pr})]' <<<"$S")"
  jq -cn --argjson state "$S" --argjson joined "$joined" --argjson statuses "$statuses" --argjson starts "$starts" \
    --argjson claims "$claims" --argjson sends "$sends" --argjson sent "$sent" --argjson rows "$rows" \
    --argjson gone_rows "$gone_rows" --argjson cards "$cards" --argjson propose "$propose" --argjson settles "$settles" \
    --argjson done "$done" --argjson holders "$holders" --argjson task_turn "$task_turn" \
    --argjson judge "$judge" --argjson left "$left" --argjson layer_prs "$layer_prs" --argjson catch_up "$catch_up" --argjson board_stack "$board_stack" \
    --argjson rate "$rate" \
    '$ARGS.named'
}

# read_run <at-limit>: the Run read into the caller's obs. A read that fails
# adds one to the failure streak and keeps why; at fail_limit in a row it runs
# <at-limit> <why>, which may change S and stop, the stop line. Then the state
# is saved and the command stops.
read_run() {
  local rc=0 why
  # A call under `||` would turn set -e off inside observe, so it runs as the
  # repo's test runner runs a case.
  set +e; obs="$(set -euo pipefail; observe 2>"$obsf")"; rc=$?; set -e
  [ "$rc" -ne 0 ] || return 0
  why="$(tail -1 "$obsf" | sed 's/^stop: //')"
  S="$(jq -c --arg why "$why" '.timer.fails += 1 | .timer.why = $why' <<<"$S")"
  stop="check failed: $why"
  # Run in this shell, not in $( ), so the step's S and stop reach save and die.
  [ "$(jq .timer.fails <<<"$S")" -lt "$fail_limit" ] || "$1" "$why"
  save
  die "$stop"
}

# run_step <var> <step> [args...]: runs a stack step in $( ) with set -e on
# again, since bash turns it off there. S takes the state the step prints,
# when it prints one, and <var> gets the step's whole JSON for its other keys.
run_step() {
  local json
  json="$(set -euo pipefail; "${@:2}")"
  if jq -e 'has("state")' <<<"$json" >/dev/null; then S="$(jq -c .state <<<"$json")"; fi
  printf -v "$1" '%s' "$json"
}

# check_at_limit <why>: no one wakes the agent's own check; its stop line says
# the user must act.
check_at_limit() {
  stop="check failed $(jq .timer.fails <<<"$S") times in a row: $1. You must act, then say check now."
}

# watch_at_limit <why>: no one reads a watcher's stop line, so it wakes the
# orchestrator thread, once a streak. A failed read hands back no T3 statuses.
watch_at_limit() {
  if [ "$(jq '.timer.alerted != true' <<<"$S")" = true ] && [ "$(wake '{}')" = true ]; then
    S="$(jq -c '.timer.alerted = true' <<<"$S")"
  fi
}

cmd_check() {
  in_t3
  led_run
  [ "$(jq -r .status <<<"$S")" != stopped ] || die "the run in $slug is stopped; say /$(jq -r .skill <<<"$S") resume"
  local obs seen sr sp why line
  lock_claims
  read_run check_at_limit
  # A thread launches in its repo's T3 project, so a start's folder becomes
  # one first. A folder T3 will not take fails that claim alone.
  while IFS=$'\t' read -r sr sp; do
    bash "$core/launch/project.sh" "$sp" >/dev/null 2>"$errf" && continue
    why="$(tail -1 "$errf" | sed 's/^stop: //')"
    obs="$(jq -c --arg r "$sr" --arg why "$why" '.starts |= map(select(.ref != $r))
      | .claims |= map(if .ref == $r then .status = "failed" | .why = $why else . end)' <<<"$obs")"
  done < <(jq -r '.starts[] | [.ref, .path] | @tsv' <<<"$obs")

  # seen: the rows and status of this check, so the next one can tell the
  # timer whether anything moved. A run from before it has none: all changed.
  seen="$(jq -c '.seen // {}' <<<"$S")"
  S="$(jq -cn --argjson o "$obs" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    "$good_check_jq$turn_jq"'$o.state | .threads += $o.claims | take_turn($o.task_turn) | good_check($at)
     | if $o.done then .status = "done" else . end
     | .seen = {status: .status, issues: ($o.rows | map({key: .ref, value: .}) | from_entries)}')"
  # A start counts as a change even on a row that did not move, as after a
  # resume: the post must link the new thread. The conflicts are the
  # watcher's to send, so the line lists none.
  line="$(jq -cn --arg run "$run" --argjson S "$S" --argjson o "$obs" --argjson seen "$seen" "$run_repos_jq$label_jq"'
    $o.starts as $starts | $o.rows as $rows | $o.joined as $joined | $o.done as $done
    | $o.propose as $propose | $o.settles as $settles | $o.statuses as $ts | $o.cards as $cards
    | '"$next_jq"'
    ($rows | map(. as $r | . + {changed: (($starts | any(.ref == $r.ref))
      or (($seen.issues // {})[$r.ref] != $r))} + next)) as $marked
    | {run: $run, status: $S.status, starts: $starts, settles: $settles, issues: $marked, joined: $joined, done: $done,
       propose: $propose, rate: $o.rate, judge: $o.judge, left: $o.left, catch_up: $o.catch_up}
    | . + {changed: (any($marked[]; .changed) or $joined != [] or .propose != [] or $settles != [] or $done or $seen.status != $S.status
        or .rate != [] or .judge != [] or .left != [] or .catch_up != null)}
    + if $done then {summary: [$rows[] | .ref as $r | {ref, label, number, title,
        stages: (reduce ($S.threads[] | select(.ref == $r) | .stage) as $x ([]; if index([$x]) then . else . + [$x] end)),
        prs, threads: [$S.threads[] | select(.ref == $r and .link != null) | .link]}],
        paths: ($S | run_repos | map(.path))}
        + if $o.board_stack then {stack: ($o.board_stack | {layers: [.layers[] | {label, title, pr: .pr.url, repairs}],
            left_out: [.left_out[] | {label, why}], link})} else {} end
      else {} end')"
  # The marks this check shows, so the watcher wakes for none of them.
  S="$(jq -c --argjson l "$line" '.timer.marked = [$l.issues[] | select(.wake) | .ref]' <<<"$S")"
  save "$S" "$obs"
  printf '%s\n' "$line"
}

# started <issue> <stage> <thread-id> <link> [--model M --effort E], or
# <issue> <stage> --failed <why>: the claim of that stage becomes the thread
# the agent launched, or a failed launch. --model and --effort name what a
# thread started on its fallback runs on, so the board shows it. A failed one is never started again; `restart` clears it. A failed
# task launch frees the task turn now, so other runs need not wait a check.
cmd_started() {
  local susage="usage: orchestrate.sh started <owner/repo> --thread <thread-id> <issue> <stage> <thread-id> <link> [--model M --effort E] | --failed <why>"
  [ $# -eq 4 ] || { [ $# -eq 8 ] && [ "$3" != --failed ] && [ "$5" = --model ] && [ -n "$6" ] && [ "$7" = --effort ] && one_of "$effort_list" "$8"; } \
    || die_usage "$susage"
  led_run
  local r st="$2" upd
  r="$(to_ref "$1")" || exit
  [ "$(jq --arg r "$r" --arg s "$st" '[.threads[] | select(.ref == $r and .stage == $s and .status == "pending")] | length' <<<"$S")" -gt 0 ] \
    || die "$(label_of "$r") has no pending thread at stage $st"
  if [ "$3" = --failed ]; then
    upd="$(jq -cn --arg why "$4" '{status: "failed", why: $why}')"
  else
    upd="$(jq -cn --arg id "$3" --arg link "$4" --arg model "${6:-}" --arg effort "${8:-}" \
      '{thread: $id, link: $link, status: "started"} + (if $model == "" then {} else {model: $model, effort: $effort} end)')"
  fi
  S="$(jq -c --arg r "$r" --arg s "$st" --argjson u "$upd" "$turn_jq"'
    (.threads | map(.ref == $r and .stage == $s and .status == "pending") | rindex(true)) as $i
    | .threads[$i] += $u
    | if $u.status == "failed" then free_turn($r) else . end' <<<"$S")"
  save
}

# place <issue> <worktree> <branch>: a ship-stack thread asks for its Place,
# per stack_place. The whole step runs under the run's lock, so two threads
# that ask at once get two Places.
cmd_place() {
  [ $# -eq 3 ] || die_usage "usage: orchestrate.sh place <owner/repo> --thread <thread-id> <issue> <worktree> <branch>"
  led_run
  local r step was
  r="$(to_ref "$1")" || exit
  [ "$(jq -r .skill <<<"$S")" = ship-stack ] || die "place is only for a ship-stack Run"
  [ "$(jq --arg r "$r" '.set | index([$r]) != null' <<<"$S")" = true ] || die "$(label_of "$r") is not in the set"
  was="$S"
  run_step step stack_place "$r" "$2" "$3"
  jq -en --argjson a "$was" --argjson b "$S" '$a == $b' >/dev/null || save
  jq -r .answer <<<"$step"
}

# finish: after the user merged the Stack, close-epics and sync. Said
# before, it lists each Layer's PR that is not merged, one `open <url>`
# line each, and changes nothing.
cmd_finish() {
  [ $# -eq 0 ] || die_usage "usage: orchestrate.sh finish <owner/repo> --thread <thread-id>"
  led_run
  [ "$(jq -r .skill <<<"$S")" = ship-stack ] || die "finish is only for a ship-stack Run"
  local layer_prs open
  layer_prs="$(stack_prs)"
  open="$(jq -r --argjson lp "$layer_prs" '.stack.layers[] | $lp[.ref] | select(. != null and .state != "MERGED") | "open \(.url)"' <<<"$S")"
  if [ -n "$open" ]; then printf '%s\n' "$open"; return; fi
  close_epics
  sync_all
}

# catch-up: the Catch-up pass's move of the Layer a check named in
# catch_up, per stack_catch_up.
cmd_catch_up() {
  [ $# -eq 0 ] || die_usage "usage: orchestrate.sh catch-up <owner/repo> --thread <thread-id>"
  led_run
  [ "$(jq -r .skill <<<"$S")" = ship-stack ] || die "catch-up is only for a ship-stack Run"
  local prs step
  prs="$(stack_prs)"
  run_step step stack_catch_up "$prs"
  save
  jq -r .line <<<"$step"
  return "$(jq -r .code <<<"$step")"
}

# judged <issue> in|out|ask <why>: the orchestrator's judgment of an issue a
# ship-stack check listed in judge. In joins the set, and repairs the Layer
# that made its line, when its line is inside the Stack's diff; out leaves it
# out with the reason; ask keeps it waiting for the user, off the judge list.
cmd_judged() {
  [ $# -eq 3 ] && [[ "$2" =~ ^(in|out|ask)$ ]] && [ -n "$3" ] \
    || die_usage "usage: orchestrate.sh judged <owner/repo> --thread <thread-id> <issue> in|out|ask <why>"
  led_run
  local r label
  r="$(to_ref "$1")" || exit
  label="$(label_of "$r")"
  [ "$(jq --arg r "$r" '(.stack.judging // {}) | has($r)' <<<"$S")" = true ] || die "$label waits for no judgment"
  case "$2" in
    in) S="$(jq -c --arg r "$r" '.stack.judging[$r] as $f | .set += [$r] | .made += [$r]
          | (if $f.in_diff == true then .stack.repairs[$r] = $f.layer_pr else . end) | del(.stack.judging[$r])' <<<"$S")" ;;
    out) S="$(jq -c --arg r "$r" --arg w "$3" '.removed += [$r] | .stack.why[$r] = $w | del(.stack.judging[$r])' <<<"$S")" ;;
    ask) S="$(jq -c --arg r "$r" --arg w "$3" '.stack.judging[$r].asked = $w' <<<"$S")" ;;
  esac
  save
  printf '%s %s · %s\n' "$label" "$([ "$2" = ask ] && echo asked || echo "$2")" "$3"
}

# rating_of --unknowns low|high <why> --stakes low|high <why>: the rating as
# one JSON object, {level, unknowns: {answer, why}, stakes: {answer, why}, at},
# with the level by difficulty_level. Returns 1 on any other words.
rating_of() {
  [ $# -eq 6 ] && [ "$1" = --unknowns ] && [ "$4" = --stakes ] && one_of 'low|high' "$2" && one_of 'low|high' "$5" \
    && [ -n "$3" ] && [ -n "$6" ] || return 1
  jq -cn --arg l "$(difficulty_level "$2" "$5")" --arg u "$2" --arg uw "$3" --arg s "$5" --arg sw "$6" \
    --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{level: $l, unknowns: {answer: $u, why: $uw}, stakes: {answer: $s, why: $sw}, at: $at}'
}

# rate_issue <ref> <issue json>: the rating writer, route/rate.sh, on the
# issue with the run's saved answers for it. Prints each line it gives.
rate_issue() {
  local g
  g="$(jq -c --arg r "$1" '.ratings[$r]' <<<"$S")"
  run_prs "$2" | bash "$core/route/rate.sh" "${1%#*}" --unknowns "$(jq -r .unknowns.answer <<<"$g")" "$(jq -r .unknowns.why <<<"$g")" \
    --stakes "$(jq -r .stakes.answer <<<"$g")" "$(jq -r .stakes.why <<<"$g")" --name "$(label_of "$1")" | jq -r '.lines[]'
}

# rated <issue> --unknowns ... --stakes ..., or <issue> --failed <why>: the
# orchestrator's rating of a ticket a check listed in rate. It saves the
# rating, so the next check starts the ticket at its level, and writes it to
# the issue (rate_issue). A failed rating saves why: the ticket starts on medium
# and is not rated again.
cmd_rated() {
  local rusage="usage: orchestrate.sh rated <owner/repo> --thread <thread-id> <issue> --unknowns low|high <why> --stakes low|high <why> | --failed <why>"
  [ $# -ge 1 ] || die_usage "$rusage"
  local word="$1" r g got j
  shift
  if [ "${1:-}" = --failed ]; then
    [ $# -eq 2 ] && [ -n "$2" ] || die_usage "$rusage"
    g="$(jq -cn --arg w "$2" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '{failed: $w, at: $at}')"
  else
    g="$(rating_of "$@")" || die_usage "$rusage"
  fi
  led_run
  r="$(to_ref "$word")" || exit
  [ "$(jq --arg r "$r" '.set | index([$r]) != null' <<<"$S")" = true ] || die "$(label_of "$r") is not in the set"
  S="$(jq -c --arg r "$r" --argjson g "$g" '.ratings[$r] = $g' <<<"$S")"
  save
  if [ "$(jq -r '.failed // empty' <<<"$g")" != "" ]; then
    echo "not rated $(label_of "$r"): $(jq -r .failed <<<"$g")"; return
  fi
  if ! got="$(read_issues "$r")"; then
    echo "not labeled $(label_of "$r"): $(tail -1 "$errf")"; return
  fi
  j="$(jq -c --arg r "$r" '.[$r]' <<<"$got")"
  if [ "$j" = null ] || jq -e .error <<<"$j" >/dev/null; then
    echo "not labeled $(label_of "$r"): $(jq -r '.error // "not found"' <<<"$j")"; return
  fi
  rate_issue "$r" "$j" || exit 1
}

# settled <thread-id> <run-id> [--kept <why>]: what the agent did with a
# /grill or /triage thread a check listed in settles: settled it at that
# turn, or kept it open for the user, with why.
cmd_settled() {
  local susage="usage: orchestrate.sh settled <owner/repo> --thread <thread-id> <thread-id> <run-id> [--kept <why>]"
  [ $# -eq 2 ] || { [ $# -eq 4 ] && [ "$3" = --kept ] && [ -n "$4" ]; } || die_usage "$susage"
  led_run
  local id="$1" upd
  [ "$(jq --arg t "$id" '[.threads[] | select(.thread == $t and .status == "started" and (.command == "grill" or .command == "triage"))] | length' <<<"$S")" -gt 0 ] \
    || die "$id is no grill or triage thread of this run"
  upd="$(jq -cn --arg run "$2" --arg why "${4:-}" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{verdict: (if $why == "" then "settled" else "kept" end), run: $run, why: (if $why == "" then null else $why end), at: $at}')"
  S="$(jq -c --arg t "$id" --argjson u "$upd" '
    (.threads | map(.thread == $t) | rindex(true)) as $i
    | .threads[$i].settle = $u' <<<"$S")"
  save
}

# proposed <n> <route> [--size S] [--unknowns ... --stakes ...]: the route
# the agent proposed for unlabeled #n, and the size and the Difficulty it read
# from the code, kept with any answer the user already gave. The rating is
# saved as `rated` saves one, and a yes to ship writes it to the issue. `unsure` is a proposal with no route. A ship needs the size;
# a task, a close, and a cut take none, since none builds code. Prints the model
# and effort the thread would get, from the Router. A Router stop, or an
# issue it could not read, keeps the proposal and prints the reason as `why`.
cmd_proposed() {
  local pusage="usage: orchestrate.sh proposed <owner/repo> --thread <thread-id> <issue> $route_list|unsure [--size $size_list] [--unknowns low|high <why> --stakes low|high <why>]"
  [ $# -ge 2 ] && [[ "$2" =~ ^($route_list|unsure)$ ]] || die_usage "$pusage"
  local word="$1" r route="$2" size="" got j line why="" g=""
  shift 2
  if [ "${1:-}" = --size ]; then
    [ $# -ge 2 ] || die_usage "$pusage"
    size="$(printf '%s' "$2" | tr '[:lower:]' '[:upper:]')"
    one_of "$size_list" "$size" || die_usage "$pusage"
    shift 2
  fi
  if [ $# -gt 0 ]; then g="$(rating_of "$@")" || die_usage "$pusage"; fi
  case "$route" in
    ship) [ -n "$size" ] || die "a ship proposal needs --size $size_list" ;;
    task|close|cut) [ -z "$size" ] || die "a $route proposal takes no --size" ;;
  esac
  led_run
  r="$(to_ref "$word")" || exit
  [ "$(jq --arg r "$r" '.set | index([$r]) != null' <<<"$S")" = true ] || die "$(label_of "$r") is not in the set"
  S="$(jq -c --arg i "$r" --arg r "$route" --arg z "$size" \
    '((.proposals // {})[$i] // {}) as $p | .proposals[$i] = {route: $r, answer: $p.answer}
       + (if $p.labeled then {labeled: $p.labeled} else {} end) + (if $z == "" then {} else {size: $z} end)' <<<"$S")"
  [ -z "$g" ] || S="$(jq -c --arg i "$r" --argjson g "$g" '.ratings[$i] = $g' <<<"$S")"
  save
  line="null"
  if one_of "$route_list" "$route"; then
    if ! got="$(read_issues "$r")"; then
      why="$(tail -1 "$errf")"
    else
      j="$(jq -c --arg r "$r" '.[$r]' <<<"$got")"
      if [ "$j" = null ]; then why="not found"
      elif jq -e .error <<<"$j" >/dev/null; then why="$(jq -r .error <<<"$j")"
      else
        line="$(route_for "$r" "$j" "$route")"
        [ "$(jq -r .stop <<<"$line")" != true ] || why="$(jq -r .reason <<<"$line")"
      fi
    fi
  fi
  jq -cn --arg i "$r" --arg label "$(label_of "$r")" --arg r "$route" --arg z "$size" --argjson l "$line" --arg why "$why" \
    --arg d "$(jq -r '.level // empty' <<<"${g:-null}")" \
    '{ref: $i, label: $label, route: $r, size: (if $z == "" then null else $z end)}
     + (if $d == "" then {} else {difficulty: $d} end) + {model: $l.model, effort: $l.effort}
     + (if $why == "" then {} else {why: $why} end)'
}

# label_answers <proposals before> <refs>: write each ref's answer to its
# issue through the label writer, route/answer-label.sh, after one read of
# the issues, and keep the label it wrote as the proposal's `labeled`. The
# writer takes off the label this run wrote for the old answer, so a changed
# answer leaves one label; a label a teammate added stays. Prints the
# writer's line for each ref, and `not labeled <label>: <why>` for an issue
# the read did not give; the thread starts either way.
label_answers() {
  local refs=() r got j old answer size flags out
  while IFS= read -r r; do refs+=("$r"); done <<<"$2"
  if ! got="$(read_issues "${refs[@]}")"; then
    for r in "${refs[@]}"; do echo "not labeled $(label_of "$r"): $(tail -1 "$errf")"; done
    return
  fi
  for r in "${refs[@]}"; do
    # Only the label this run wrote comes off: one a teammate added stays.
    old="$(jq -r --arg r "$r" '.[$r].labeled // empty' <<<"$1")"
    j="$(jq -c --arg r "$r" '.[$r]' <<<"$got")"
    if [ "$j" = null ] || jq -e .error <<<"$j" >/dev/null; then
      echo "not labeled $(label_of "$r"): $(jq -r '.error // "not found"' <<<"$j")"
      continue
    fi
    # A label the run wrote that is gone from the issue is no longer the
    # run's: one put back later is a teammate's.
    if [ -n "$old" ] && ! jq -e --arg o "$old" 'any(.labels[]?; ascii_downcase == ($o | ascii_downcase))' <<<"$j" >/dev/null; then
      old=""
      S="$(jq -c --arg r "$r" '.proposals[$r] |= del(.labeled)' <<<"$S")"; save
    fi
    answer="$(jq -r --arg r "$r" '.proposals[$r].answer' <<<"$S")"
    size="$(jq -r --arg r "$r" '.proposals[$r].size // empty' <<<"$S")"
    # A proposal keeps its size after a later answer that is not ship.
    flags=()
    [ "$answer" != ship ] || flags+=(--size "$size")
    [ -z "$old" ] || flags+=(--remove "$old")
    out="$(run_prs "$j" | bash "$core/route/answer-label.sh" "${r%#*}" "$answer" ${flags[@]+"${flags[@]}"} --name "$(label_of "$r")")" || exit 1
    if [ "$(jq -r .wrote <<<"$out")" = true ]; then
      # Saved before the next issue, so a batch cut short keeps it.
      S="$(jq -c --arg r "$r" --argjson o "$out" '.proposals[$r] |= (if $o.label == null then del(.labeled) else .labeled = $o.label end)' <<<"$S")"; save
    fi
    jq -r '.line // empty' <<<"$out"
    if [ "$answer" = ship ] && [ "$(jq -r .wrote <<<"$out")" = true ] \
       && [ -n "$(jq -r --arg r "$r" '(.ratings // {})[$r].unknowns // empty' <<<"$S")" ]; then
      rate_issue "$r" "$j" || exit 1
    fi
  done
}

# change add <issue>... and remove <issue>...: the set. A removed issue keeps its
# thread records and never joins again by itself.
# change restart <n>: drop #n's newest thread record, so the next check
# starts a fresh thread at #n's stage.
# change ship review|ready|merge <n>|all: the ship mode a ticket's /ship
# thread starts with; with none set, the thread picks it. It reaches only
# issues whose ticket thread has not started: for `all`, each started one
# keeps the old default as its own, "" when the thread picked. An unlabeled issue answered `ship` started its
# ticket thread at stage unlabeled.
# change answer <n>|all <word> [--size S]: the user's answer to a proposal.
# `yes` takes the proposed route; `all` takes only `yes` or `skip`, and fills
# only the proposals with no answer yet, so a per-issue answer given first
# stays. A ship answer needs a size, given with --size or on the proposal.
# Each answer this call set is then written to its issue as a label, per
# label_answers.
# change use <n>|all: the model and effort a thread gets, for one issue or
# for all; one issue's value wins, field by field.
cmd_change() {
  led_run
  local what="${1:-}" refs a r
  case "$what" in
    add|remove)
      shift; [ $# -gt 0 ] || die_usage "usage: orchestrate.sh change <owner/repo> --thread <thread-id> $what <issue>..."
      refs=""
      for a in "$@"; do r="$(to_ref "$a")" || exit; refs="$refs$r"$'\n'; done
      refs="$(printf '%s' "$refs" | jq -Rcs 'split("\n") | map(select(. != ""))')"
      if [ "$what" = add ]; then
        S="$(jq -c --argjson a "$refs" '.set += [$a[] as $x | select(.set | index([$x]) | not) | $x] | .removed -= $a' <<<"$S")"
      else
        # A ticket with its Place is a Layer: PRs above it rest on it.
        r="$(jq -r --argjson a "$refs" 'first(.stack.layers[]? | select(.ref as $r | $a | index([$r])) | .ref) // empty' <<<"$S")"
        [ -z "$r" ] || die "$(label_of "$r") has its Place in the Stack; it stays"
        S="$(jq -c --argjson a "$refs" '.set -= $a | .removed += [$a[] as $x | select(.removed | index([$x]) | not) | $x]
          | if .stack then .stack.why += ([$a[] | {key: ., value: "removed by you"}] | from_entries) else . end' <<<"$S")"
      fi
      # Either word settles a judgment, so the issue leaves the judge list.
      S="$(jq -c --argjson a "$refs" --arg w "$what" 'if .stack then .stack.judging |= with_entries(select(.key as $k | $a | index([$k]) | not))
        | (if $w == "add" then .stack.why |= with_entries(select(.key as $k | $a | index([$k]) | not)) else . end) else . end' <<<"$S")"
      ;;
    restart)
      [ -n "${2:-}" ] || die_usage "usage: orchestrate.sh change <owner/repo> --thread <thread-id> restart <issue>"
      r="$(to_ref "$2")" || exit
      [ "$(jq --arg r "$r" '[.threads[] | select(.ref == $r)] | length' <<<"$S")" -gt 0 ] \
        || die "$(label_of "$r") has no thread to restart"
      S="$(jq -c --arg r "$r" '(.threads | map(.ref == $r) | rindex(true)) as $i | .threads |= del(.[$i])' <<<"$S")"
      ;;
    ship)
      one_of "$ship_mode_list" "${2:-}" && [ -n "${3:-}" ] \
        || die_usage "usage: orchestrate.sh change <owner/repo> --thread <thread-id> ship $ship_mode_list <issue>|all"
      local mode="$2"
      [ "$mode" != merge ] || [ "$(jq -r .skill <<<"$S")" != ship-stack ] || die "a ship-stack Run merges nothing; say ship ready or ship review"
      # shellcheck disable=SC2016 # the $ names are jq variables
      local shipped='(.stage == "ticket" or (.stage == "unlabeled" and ($S.proposals // {})[.ref].answer == "ship"))'
      if [ "$3" = all ]; then
        S="$(jq -c --arg m "$mode" '
          . as $S | (.ship.default // "") as $d
          | reduce (.threads[] | select('"$shipped"') | .ref) as $r (.; .ship[$r] //= $d)
          | .ship.default = $m' <<<"$S")"
      else
        r="$(to_ref "$3")" || exit
        [ "$(jq --arg r "$r" '. as $S | [.threads[] | select(.ref == $r and '"$shipped"')] | length' <<<"$S")" -eq 0 ] \
          || die "$(label_of "$r") has started; it ships with /ship$(m="$(ship_mode "$r")"; [ -z "$m" ] || printf ' --%s' "$m")"
        S="$(jq -c --arg r "$r" --arg m "$mode" '.ship[$r] = $m' <<<"$S")"
      fi
      ;;
    use)
      local uusage="usage: orchestrate.sh change <owner/repo> --thread <thread-id> use <issue>|all [--model M] [--effort E]"
      [ -n "${2:-}" ] || die_usage "$uusage"
      local key="all" pick="{}"
      [ "$2" = all ] || { key="$(to_ref "$2")" || exit; }
      shift 2
      while [ $# -gt 0 ]; do
        case "$1" in
          --model) [ -n "${2:-}" ] || die_usage "$uusage" "--model needs a name"; pick="$(jq -c --arg v "$2" '.model = $v' <<<"$pick")"; shift 2 ;;
          --effort)
            one_of "$effort_list" "${2:-}" || die_usage "$uusage" "--effort must be $(spelled "$effort_list"), got: ${2:-nothing}"
            pick="$(jq -c --arg v "$2" '.effort = $v' <<<"$pick")"; shift 2 ;;
          *) die_usage "$uusage" "unexpected argument: $1" ;;
        esac
      done
      S="$(jq -c --arg k "$key" --argjson p "$pick" '.use[$k] = ((.use[$k] // {}) + $p)' <<<"$S")"
      ;;
    answer)
      local ausage="usage: orchestrate.sh change <owner/repo> --thread <thread-id> answer <issue>|all yes|skip|$route_list [--size $size_list]"
      local size=""
      if [ $# -eq 5 ] && [ "$4" = --size ]; then
        size="$(printf '%s' "$5" | tr '[:lower:]' '[:upper:]')"
        one_of "$size_list" "$size" || die_usage "$ausage" "--size must be $(spelled "$size_list"), got: $5"
        [ "$3" = ship ] || die_usage "$ausage" "--size goes only with ship"
        set -- "$1" "$2" "$3"
      fi
      [ $# -eq 3 ] && [[ "$3" =~ ^(yes|skip|$route_list)$ ]] || die_usage "$ausage"
      local word="$3" before
      before="$(jq -c '.proposals // {}' <<<"$S")"
      if [ "$2" = all ]; then
        case "$word" in yes|skip) ;; *) die_usage "$ausage" ;; esac
        S="$(jq -c --arg w "$word" '.proposals = ((.proposals // {}) | map_values(
          if .answer != null then .
          elif $w == "skip" then .answer = "skip"
          elif .route != null and .route != "unsure" then .answer = .route
          else . end))' <<<"$S")"
      else
        r="$(to_ref "$2")" || exit
        [ "$(jq --arg r "$r" '.set | index([$r]) != null' <<<"$S")" = true ] || die "$(label_of "$r") is not in the set"
        if [ "$word" = yes ]; then
          word="$(jq -r --arg r "$r" '(.proposals // {})[$r].route // "unsure"' <<<"$S")"
          [ "$word" != unsure ] || die "$(label_of "$r") has no proposal to say yes to; name a skill"
        fi
        [ "$word" != ship ] || [ -n "$size" ] || [ -n "$(jq -r --arg r "$r" '(.proposals // {})[$r].size // empty' <<<"$S")" ] \
          || die "$(label_of "$r") has no size for /ship: size it from the code, then answer ship --size $size_list"
        S="$(jq -c --arg r "$r" --arg w "$word" --arg z "$size" '.proposals[$r] = ((.proposals // {})[$r] // {})
          + {route: ((.proposals // {})[$r].route), answer: $w} + (if $z == "" then {} else {size: $z} end)' <<<"$S")"
      fi
      save
      local set_refs
      if [ "$2" = all ]; then
        set_refs="$(jq -r --argjson b "$before" '. as $S | .set[] | select(($S.proposals // {})[.].answer != null and $b[.].answer == null)' <<<"$S")"
      else
        set_refs="$r"
      fi
      [ -z "$set_refs" ] || label_answers "$before" "$set_refs"
      return
      ;;
    *) die_usage "usage: orchestrate.sh change <owner/repo> --thread <thread-id> add|remove|restart|ship|use|answer ..." ;;
  esac
  save
}

# timer --every <min> | pause | resume | stop: how often the watcher checks,
# and the run's status. Pause and stop end the watcher; the watcher reads the
# interval before each wait. Prints the status and interval as one JSON line.
cmd_timer() {
  led_run
  case "${1:-}" in
    --every)
      [[ "${2:-}" =~ ^[0-9]+$ ]] && [ "$2" -ge 1 ] || die_usage "usage: orchestrate.sh timer <owner/repo> --thread <thread-id> --every <min> | pause | resume | stop" "check every takes 1 minute or more"
      S="$(jq -c --argjson e "$2" '.timer.every = $e' <<<"$S")" ;;
    pause|resume|stop)
      case "$(jq -r .status <<<"$S")" in done) die "the run in $slug is done" ;; esac
      case "$1" in pause) st=paused; stop_watcher ;; resume) st=running ;; stop) st=stopped; stop_watcher ;; esac
      S="$(jq -c --arg s "$st" '.status = $s' <<<"$S")" ;;
    *) die_usage "usage: orchestrate.sh timer <owner/repo> --thread <thread-id> --every <min> | pause | resume | stop" ;;
  esac
  save
  jq -c '{status, every: .timer.every}' <<<"$S"
}

# resume --env <id> --harness <name> [--run <run-id>]: the repo's unfinished
# run, one that is not done, goes on from this thread; with several, --run names it. Prints
# the run's name, which the thread takes as its title, and the check interval.
cmd_resume() {
  local rusage="usage: orchestrate.sh resume <owner/repo> --thread <thread-id> --env <environment-id> --harness <name> [--run <run-id>]"
  local env="" harness="" pick="" d found=() list=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --env) env="${2:-}"; shift 2 ;;
      --harness) harness="${2:-}"; shift 2 ;;
      --run) pick="${2:-}"; shift 2 ;;
      *) die_usage "$rusage" "unexpected argument: $1" ;;
    esac
  done
  [ -n "$env" ] && [ -n "$harness" ] || die_usage "$rusage"
  known_harness "$harness"
  in_t3
  for d in "$runs"/*/; do
    [ -f "$d/state.json" ] && [ "$(jq -r .status "$d/state.json")" != done ] || continue
    [ -z "$pick" ] || [ "$(basename "$d")" = "$pick" ] || continue
    found+=("${d%/}")
  done
  [ "${#found[@]}" -gt 0 ] || die "no run ${pick:+$pick }to resume in $slug"
  if [ "${#found[@]}" -gt 1 ]; then
    for d in "${found[@]}"; do list="${list:+$list, }$(basename "$d") $(jq -r '"\(.link) \(.status)"' "$d/state.json")"; done
    die "several unfinished Runs in $slug; say which, then resume --run <run-id>: $list"
  fi
  run="${found[0]}"
  lead_free "$run"
  lock_run
  S="$(jq -c "$to_refs_jq"'to_refs(.repo)' "$run/state.json")"
  S="$(jq -c --arg l "$(thread_link "$(jq -r .name <<<"$S")" "$thread")" --arg thread "$thread" --arg env "$env" --arg harness "$harness" \
    '.thread = $thread | .link = $l | .env = $env | .harness = $harness | .status = "running" | .timer.fails = 0 | .timer.alerted = false' <<<"$S")"
  save
  copy_page
  jq -cn --arg run "$run" --argjson S "$S" '{run: $run, name: $S.name, every: $S.timer.every}'
}

# sync: the default branch of each main checkout the newest run worked in,
# fast-forwarded to origin's, one line per repo, led by the repo's name, so clean-worktrees judges the merged
# work. It only fast-forwards: the checkout is the user's, so their branch,
# commits, and edits stay. A branch that cannot move exits 0 with a
# `not updated` line, since the done run goes on to prune anyway.
cmd_sync() {
  [ $# -eq 0 ] || die_usage "usage: orchestrate.sh sync <owner/repo> --thread <thread-id>"
  led_run
  sync_all
}

# sync_all: sync's lines, under the run's lock.
sync_all() {
  local rr p state text
  while IFS=$'\t' read -r rr p; do
    IFS=$'\t' read -r state text <<<"$(sync_one "$rr" "$p")"
    printf '%s: %s\n' "${rr#*/}" "$text"
  done < <(jq -r "$run_repos_jq"'run_repos[] | [.repo, .path] | @tsv' <<<"$S")
}

# sync_one <owner/repo> <path>: sync's state, a tab, and its line for one repo.
sync_one() {
  local def
  def="$(sync_fetch "$1" "$2")" || { printf 'kept\t%s\n' "$def"; return 0; }
  sync_move "$2" "$def"
}

# sync_fetch <owner/repo> <path>: the repo's default branch fetched into its
# origin tracking ref. Prints the branch's name, or sync's `not updated`
# line and returns 1.
sync_fetch() {
  local repo="$1" path="$2" out err
  gh_out repo view "$repo" --json defaultBranchRef -q .defaultBranchRef.name \
    || { printf '%s not updated: gh could not name the default branch: %s\n' "$repo" "$err"; return 1; }
  # The refspec is named, since the clone's own fetch refspec may leave the default branch out.
  # The watcher runs this unattended: a prompt would never be answered, and
  # FETCH_HEAD is the user's, as the target of their own `git merge FETCH_HEAD`.
  GIT_TERMINAL_PROMPT=0 git -C "$path" fetch --quiet --no-write-fetch-head origin "+refs/heads/$out:refs/remotes/origin/$out" 2>"$errf" \
    || { printf '%s not updated: fetch failed: %s\n' "$out" "$(tail -1 "$errf")"; return 1; }
  printf '%s\n' "$out"
}

# sync_move <path> <branch>: the branch fast-forwarded to its fetched origin
# tracking ref. Prints its state, moved, same, or kept, a tab, and sync's
# line for it.
sync_move() {
  local path="$1" def="$2" new old where
  new="$(git -C "$path" rev-parse --verify --quiet "refs/remotes/origin/$def")"
  old="$(git -C "$path" rev-parse --verify --quiet "refs/heads/$def")" \
    || { printf 'kept\t%s not updated: no local %s branch\n' "$def" "$def"; return 0; }
  [ "$old" != "$new" ] \
    || { printf 'same\t%s up to date at %s\n' "$def" "$(git -C "$path" rev-parse --short=7 "$new")"; return 0; }
  git -C "$path" merge-base --is-ancestor "$old" "$new" \
    || { printf 'kept\t%s not updated: it has commits origin/%s lacks\n' "$def" "$def"; return 0; }
  where="$(bash "$core/git/checkout.sh" holder "$path" "$def")"
  if [ -n "$where" ]; then
    # Git's defaults overwrite an ignored file in the way, and a user's
    # merge.autoStash carries edits across the move into a conflict.
    git -C "$where" merge --ff-only --no-autostash --no-overwrite-ignore --quiet "$new" 2>"$errf" \
      || { printf 'kept\t%s not updated: %s\n' "$def" "$(head -1 "$errf")"; return 0; }
  else
    # The old value makes git refuse a ref that moved since it was read.
    git -C "$path" update-ref "refs/heads/$def" "$new" "$old" 2>"$errf" \
      || { printf 'kept\t%s not updated: %s\n' "$def" "$(head -1 "$errf")"; return 0; }
  fi
  printf 'moved\t%s fast-forwarded %s..%s\n' "$def" "$(git -C "$path" rev-parse --short=7 "$old")" "$(git -C "$path" rev-parse --short=7 "$new")"
}

# The last check's rows hold each open epic at stage epic; a closed one is at done.
cmd_close_epics() {
  [ $# -eq 0 ] || die_usage "usage: orchestrate.sh close-epics <owner/repo> --thread <thread-id>"
  led_run
  close_epics
}

# close_epics: close-epics' lines, under the run's lock.
close_epics() {
  # An epic stays at stage epic all run long, with open sub-issues; only a done run makes the close safe.
  [ "$(jq -r .status <<<"$S")" = done ] || die "the run in $slug is not done; close-epics runs only at its end"
  local pending left got r kind val closed out err
  pending="$(jq -r '.seen.issues // {} | .[] | select(.stage == "epic") | .ref' <<<"$S")"
  # Each pass reads the epics again just before the close, since a sub-issue
  # can open again after the last check. An inner epic closes a pass before
  # its parent, so a parent waits for the pass after.
  while [ -n "$pending" ]; do
    # shellcheck disable=SC2086 # one word per ref
    if ! got="$(read_issues $pending)"; then
      while IFS= read -r r; do printf '%s not closed: could not read it: %s\n' "$(label_of "$r")" "$(tail -1 "$errf")"; done <<<"$pending"
      return 0
    fi
    closed=0; left=""
    while IFS= read -r r; do
      IFS=$'\t' read -r kind val < <(jq -r --arg r "$r" '.[$r] as $i
        | if $i == null then ["error", "not found"]
          elif $i.error then ["error", $i.error]
          elif $i.state == "CLOSED" then ["closed", ""]
          elif any($i.closedByPullRequestsReferences.nodes[]; .state == "OPEN") then
            ["pr", ([$i.closedByPullRequestsReferences.nodes[] | select(.state == "OPEN") | .url][0])]
          elif any($i.subIssues.nodes[]; .state == "OPEN") then
            ["sub", ([$i.subIssues.nodes[] | select(.state == "OPEN") | "\(.repository.nameWithOwner)#\(.number)"][0])]
          else ["ready", ""] end | @tsv' <<<"$got")
      case "$kind" in
        error) printf '%s not closed: could not read it: %s\n' "$(label_of "$r")" "$val" ;;
        closed) printf '%s already closed\n' "$(label_of "$r")" ;;
        pr) printf '%s not closed: %s is open\n' "$(label_of "$r")" "$val" ;;
        sub) left="$left $r=$val" ;;
        ready)
          if gh_out issue close "${r##*#}" --repo "${r%#*}" --reason completed; then
            printf '%s closed\n' "$(label_of "$r")"; closed=$((closed + 1))
          else
            printf '%s not closed: %s\n' "$(label_of "$r")" "$err"
          fi ;;
      esac
    done <<<"$pending"
    if [ "$closed" -eq 0 ]; then
      for r in $left; do printf '%s not closed: %s is still open\n' "$(label_of "${r%%=*}")" "$(label_of "${r#*=}")"; done
      return 0
    fi
    pending="$(for r in $left; do printf '%s\n' "${r%%=*}"; done)"
  done
}

# wake <statuses>: send the orchestrator thread `$<skill> check`, the run's skill, unless T3's statuses show it
# busy: mid-turn, or waiting on the user, where a message would land as the
# answer to its question. Prints true when it sent. A failed send is left on
# stderr and not recorded, so the next watcher check tries again.
wake() {
  local thread st
  thread="$(jq -r '.thread // ""' <<<"$S")"
  st="$(jq -r --arg t "$thread" '.[$t].status // ""' <<<"$1")"
  case "$st" in
    preparing|queued|starting|running|waiting) echo false; return ;;
  esac
  if "$t3" thread send "$thread" "\$$(jq -r .skill <<<"$S") check" >/dev/null 2>"$errf"; then echo true
  else printf 'wake failed: %s\n' "$(tail -1 "$errf")" >&2; echo false; fi
}

# watcher_alive <pid>: true when <pid> runs a watcher. A pid whose command is
# not a watcher is a reused pid, as after a restart.
watcher_alive() {
  [ -n "$1" ] && [[ "$(ps -p "$1" -o command= 2>/dev/null || true)" == *"orchestrate.sh watch"* ]]
}

# stop_watcher: end the run's watcher and forget it. A pid whose command is
# not a watcher is a reused pid and is left alone.
stop_watcher() {
  local pid i
  pid="$(jq -r '.timer.watcher.pid // empty' <<<"$S")"
  if watcher_alive "$pid"; then
    kill "$pid" 2>/dev/null || true
    for i in $(seq 50); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
  fi
  S="$(jq -c '.timer.watcher = null' <<<"$S")"
}

# watch_loop <run-dir> <token>: the watcher. It waits the run's interval,
# read each time, then runs one watcher check, and ends when the run is not
# running or another watcher took its place. Its log keeps only the checks
# that woke, sent, or failed.
watch_loop() {
  local dir="$1" token="$2" every line rc
  while :; do
    every="$(jq -r --arg t "$token" 'if .status == "running" and .timer.watcher.token == $t then .timer.every else "" end' "$dir/state.json")"
    [ -n "$every" ] || exit 0
    sleep $((every * 60))
    rc=0; line="$(bash "$here/orchestrate.sh" watch "$slug" --thread "$thread" --once --token "$token")" || rc=$?
    [ "$rc" -ne 3 ] || exit 0
    if [ "$rc" -ne 0 ]; then printf '%s exit %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$rc"
    elif jq -e '.woke or .sent != []' <<<"$line" >/dev/null; then printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$line"; fi
  done
}

# watch_start: a new watcher for a running run, in place of any old one. It
# runs outside the session's process tree, through ../detach/detach.sh, so it
# outlives this shell and the lead thread's idle. Its token is in the state
# before it runs, so its first check finds itself the live watcher.
watch_start() {
  in_t3
  led_run
  local st token pid
  st="$(jq -r .status <<<"$S")"
  [ "$st" = running ] || die "the run in $slug is $st; say resume"
  stop_watcher
  token="$(date -u +%Y%m%dT%H%M%SZ)-$$-$RANDOM"
  S="$(jq -c --arg t "$token" '.timer.watcher = {token: $t, pid: null}' <<<"$S")"
  save
  pid="$(bash "$core/detach/detach.sh" "$run/watch.log" bash "$here/orchestrate.sh" watch "$slug" --thread "$thread" --loop "$run" "$token")"
  S="$(jq -c --argjson p "$pid" '.timer.watcher.pid = $p' <<<"$S")"
  save
  jq -cn --argjson p "$pid" '{pid: $p}'
}

# watch_sync <token>: sync for a watcher check, so the user's local copy
# follows the run's merges. It fetches with no lock, so a slow fetch never
# delays the check the wake started. It moves each branch under the lock,
# and only while the run is running and <token>, when given, is the live
# watcher's, so a pause or stop that returned moves nothing. Each line that
# is not `up to date` goes to stderr, the watcher's log.
watch_sync() {
  local token="$1" rr p def f state line fetched=()
  unlock
  while IFS=$'\t' read -r rr p; do
    if def="$(sync_fetch "$rr" "$p")"; then fetched+=("$rr"$'\t'"$p"$'\t'"$def")
    else printf '%s: %s\n' "${rr#*/}" "$def" >&2; fi
  done < <(jq -r "$run_repos_jq"'run_repos[] | [.repo, .path] | @tsv' <<<"$S")
  [ "${#fetched[@]}" -gt 0 ] || return 0
  lock_run
  jq -e --arg t "$token" '.status == "running" and ($t == "" or .timer.watcher.token == $t)' "$run/state.json" >/dev/null || return 0
  for f in "${fetched[@]}"; do
    IFS=$'\t' read -r rr p def <<<"$f"
    IFS=$'\t' read -r state line <<<"$(sync_move "$p" "$def")"
    [ "$state" = same ] || printf '%s: %s\n' "${rr#*/}" "$line" >&2
  done
}

# watch starts the watcher. watch --once is one watcher check; a run that is
# not running, or a --token that is not the live watcher's, exits 3 with no
# output. The board gets what this check read, the issues it joined too; the
# state keeps the time, the conflicts it claimed, and the task turn's holders,
# so the agent's check still claims, joins, and
# marks what changed. It wakes the orchestrator thread when the agent must
# act: a thread to start, a proposal to make, or the run done, and once for
# each row that newly carries the wake mark (next_jq), as `you <label>`. The
# marked refs stay in .timer.marked once a wake was sent, so a mark wakes
# once; a mark that clears and comes back wakes again, and one whose wake
# did not send is tried at the next tick. It sends
# `/ready-pr` to each thread whose PR has conflicts, and fast-forwards the
# default branch of each main checkout the run works in, as sync does, with
# each line that is not `up to date` on stderr. Prints what it woke and sent
# as one JSON line.
cmd_watch() {
  local wusage="usage: orchestrate.sh watch <owner/repo> --thread <thread-id> [--once [--token <t>] | --loop <run-dir> <token>]"
  case "${1:-}" in
    "") watch_start; return ;;
    --loop) [ $# -eq 3 ] || die_usage "$wusage"; watch_loop "$2" "$3" ;;
    --once) [ $# -eq 1 ] || { [ $# -eq 3 ] && [ "$2" = --token ]; } || die_usage "$wusage" ;;
    *) die_usage "$wusage" ;;
  esac
  in_t3
  led_run
  [ "$(jq -r .status <<<"$S")" = running ] || exit 3
  [ $# -eq 1 ] || [ "$(jq -r '.timer.watcher.token // ""' <<<"$S")" = "$3" ] || exit 3
  local obs at view reasons woke=false marked
  read_run watch_at_limit
  at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  view="$(jq -c --arg at "$at" "$good_check_jq"'.state | good_check($at)' <<<"$obs")"
  # A conflict is claimed before it is sent, so a failed send is never tried
  # again; its error line goes on the conflict as failed, for the board. The
  # task turn keeps only its holders: a watcher claims no start, but a task
  # that closed frees the turn for the other runs now.
  # A ship-stack Run keeps what this check judged, linked, and moved.
  S="$(jq -c --arg at "$at" --argjson o "$obs" \
    "$good_check_jq$turn_jq"'.conflicts = ((.conflicts // []) + $o.sent) | take_turn($o.holders) | good_check($at)
    | if $o.state.stack then .stack = $o.state.stack else . end' <<<"$S")"
  save "$view" "$obs"
  local c failed='[]' above=""
  # A Layer's thread leaves the Layers above it to the Run.
  [ "$(jq -r .skill <<<"$S")" != ship-stack ] || above=" --leave-above"
  while IFS= read -r c; do
    "$t3" thread send "$(jq -r .thread <<<"$c")" "\$ready-pr --here $(jq -r .url <<<"$c")$above" >/dev/null 2>"$errf" && continue
    printf 'ready-pr send failed: %s PR #%s: %s\n' "$(jq -r .label <<<"$c")" "$(jq -r .pr <<<"$c")" "$(tail -1 "$errf")" >&2
    failed="$(jq -c --argjson c "$c" --arg e "$(tail -1 "$errf")" '. + [{ref: $c.ref, pr: $c.pr, head: $c.head, failed: $e}]' <<<"$failed")"
  done < <(jq -c '.sends[]' <<<"$obs")
  # Still under the run lock read_run took, so no check writes the state
  # between the send and this save.
  if [ "$failed" != "[]" ]; then
    S="$(jq -c --argjson f "$failed" '.conflicts |= map(. as $c
      | ($f | map(select(.ref == $c.ref and .pr == $c.pr and .head == $c.head)) | last) as $x
      | if $x then .failed = $x.failed else . end)' <<<"$S")"
    view="$(jq -c --argjson S "$S" '.conflicts = $S.conflicts' <<<"$view")"
    save "$view" "$obs"
  fi
  reasons="$(jq -c --arg h "$slug" "$label_jq"'
    [.starts[] | "start \(.label)"] + [.propose[] | "propose \(ref_label($h))"] + [.settles[] | "settle \(.label)"]
    + [.rate[] | "rate \(.label)"] + [.judge[] | "judge \(.label)"] + [.left[] | "left \(.label)"] + (if .catch_up then ["catch-up \(.catch_up.label)"] else [] end)
    + (if .done then ["done"] else [] end)' <<<"$obs")"
  marked="$(jq -c --argjson S "$S" "$label_jq"'.statuses as $ts | .cards as $cards | '"$next_jq"'
    [.rows[] | select(next.wake) | .ref]' <<<"$obs")"
  reasons="$(jq -c --argjson m "$marked" --argjson S "$S" --arg h "$slug" "$label_jq"'
    . + [$m[] | select(. as $r | ($S.timer.marked // []) | index([$r]) | not) | "you \(ref_label($h))"]' <<<"$reasons")"
  [ "$reasons" = "[]" ] || woke="$(wake "$(jq -c .statuses <<<"$obs")")"
  # Still under the run lock read_run took.
  S="$(jq -c --argjson m "$marked" --argjson woke "$woke" \
    '.timer.marked = (if $woke then $m else [(.timer.marked // [])[] | select(. as $r | $m | index([$r]))] end)' <<<"$S")"
  save "$view" "$obs"
  watch_sync "${3:-}"
  jq -cn --argjson w "$reasons" --argjson woke "$woke" --argjson o "$obs" \
    '{wake: $w, woke: $woke, sent: [$o.sends[] | {ref, pr, thread}]}'
}

case "$cmd" in
  start) cmd_start "$@" ;;
  check) cmd_check ;;
  started) cmd_started "$@" ;;
  settled) cmd_settled "$@" ;;
  proposed) cmd_proposed "$@" ;;
  change) cmd_change "$@" ;;
  timer) cmd_timer "$@" ;;
  resume) cmd_resume "$@" ;;
  sync) cmd_sync "$@" ;;
  close-epics) cmd_close_epics "$@" ;;
  watch) cmd_watch "$@" ;;
  place) cmd_place "$@" ;;
  judged) cmd_judged "$@" ;;
  rated) cmd_rated "$@" ;;
  catch-up) cmd_catch_up "$@" ;;
  finish) cmd_finish "$@" ;;
  *) die_usage "$usage" ;;
esac
