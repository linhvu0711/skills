#!/usr/bin/env bash
# ready.sh: the readiness module. One readiness verdict for a PR, with its reason.
#
#   ready.sh <owner/repo> <number> [--me <login>]
#            [--watch <sha>] [--seen <file>] [--until-sign] [--extend]
#            [--settle-sec 60] [--timeout-sec 1680] [--poll-sec 60]
#
# Every check on the head counts the same: a CI check run, a commit status,
# and a review tool's check, with no list of names, so a new, renamed, or
# skipped tool needs nothing here.
#
# Ready means, all at once: the PR is open and not a draft; no review thread
# waits for the author; no review asks for changes; GitHub says MERGEABLE
# with a merge state of CLEAN, HAS_HOOKS, or BEHIND; at least one check or
# status is on the head; every check the base branch requires is on the head;
# and the newest run of no check on the head is red or pending. A merge state
# of BLOCKED counts as ready only when the one thing missing is an approving
# review. A merge state of UNKNOWN is GitHub still computing: it is asked
# again a few times before it counts.
#
# A review tool starts its check seconds after a push and ends it after its
# comments, and one that finds problems ends grey (neutral), not red. So
# --watch <sha> first waits --settle-sec from its window's start, for the
# checks to start, then reads the head's checks and threads every --poll-sec
# until none is pending, the head is no longer <sha>, or --timeout-sec from
# its window's start passed; then the verdict. A watch starts a window, and
# with --seen writes `clock start <epoch>` to the file; a watch with
# --until-sign goes on in the window of the file's last start line, so it
# waits only what is left of the settle and of the window, and needs no
# numbers from the caller. The limit counts real time, the settle wait and
# each gh call too, so the default, 28 minutes, ends before the 30-minute cap
# on a line-by-line watch (../../core/subagents/harness.md) and still outlasts
# a 25-minute CI run. A red check does not end the watch. Each poll prints one
# line per red check, per waiting thread, and per sign it has not printed yet,
# in the order they come:
#   RED <name> · workflow <workflow> · step <failed step> · <state> · <url>
#   THREAD <thread line, as below>
#   SIGN comment <login> · new|edited · <id> · <updated_at> :: <text, 120 chars>
#   SIGN review <login> · <state> · <id> · <submitted_at> :: <text, 120 chars>
#   SIGN reaction <login> · <emoji> · <created_at>
# A sign is an issue comment, new or edited, a review, or an emoji on the PR,
# from anyone but --me, so the caller can tell from it how a review tool that
# shows its state outside a check is doing; the script names no tool and
# judges nothing.
# --seen <file> keeps its clock lines and the key of each line printed, one
# per line (`red <url>`, `thread <id>`, `comment <id> <updated_at>`,
# `review <id>`, `reaction <id>`), so a second watch on the same file prints
# none of them again. --until-sign ends the watch at its first new line, in
# place of when no check is pending: for a watch the caller starts again while
# a review tool still runs.
# --extend, with --seen, gives the window one fresh --timeout-sec, once per
# file: it writes `clock extend <epoch>`, and this watch and each later one
# with --until-sign count from it; the settle still counts from the last
# start. A second --extend on the same file stops, exit 64.
# A check is known by its URL, so a rerun's new attempt prints again; one with
# no URL is known by its name. The failed step comes from the Actions job the
# URL names; `-` for a check from outside Actions, or a
# failed lookup. The watch polls an API, so it costs no model tokens; run it
# as a line-by-line watch, so each line wakes the session.
#
# Each reason it is not ready is `waiting` when time alone clears it (a check
# still pending, no checks yet, GitHub still computing, a required check not
# posted while a check is pending, a head that moved during --watch) and `blocked` when it needs work or a
# person. Prints line 1 the verdict, line 2 the reason, then one line per
# review thread that waits for the author:
#   <thread node id> <path>:<line> last=<login> :: <first comment, 120 chars>
# A thread waits when it is not resolved and its last comment is not by --me
# (default: the login `gh api user` prints).
# The verdict and its exit code:
#   READY <url>                          0  the reason is `checks: <n> green on <sha>
#   READY <url> (waiting for approval)   0  · open threads: 0 · merge state: <state>`
#   BLOCKED <url>                        1  the reason lists every reason, `; ` between;
#   WAITING <url>                        2  (no blocked reason among them) a red check
#                                           blocks, a pending one waits; each is named,
#                                           as in `1 check(s) red: test`
#                                           <sha> is the whole head SHA, which /ship merges at
# A gh call that fails is BLOCKED with the reason `gh failed: <its last error
# line>`, on the first fail outside the watch. In the watch, a read that fails
# is tried again every --poll-sec until the limit, then BLOCKED with
# `gh failed: <line>; still failing when the watch's <n> s limit passed`; an
# `HTTP 401` is BLOCKED at once, since a login does not come back by waiting.
# A bad flag or argument is `stop: …` when there is a why, then the usage, on
# stderr, exit 64. Never merges.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$here/../../../core/die.sh"
usage='usage: ready.sh <owner/repo> <number> [--me <login>] [--watch <sha>] [--seen <file>] [--until-sign] [--extend] [--settle-sec N] [--timeout-sec N] [--poll-sec N]'

repo=""; num=""; me=""; watch_sha=""; seen_file=""; until_sign=0; extend=0; settle=60; timeout=1680; poll=60
while [ $# -gt 0 ]; do
  case "$1" in
    --me) me="${2:-}"; shift 2 ;;
    --watch) watch_sha="${2:-}"; shift 2 ;;
    --seen) [ -n "${2:-}" ] || die_usage "$usage" "--seen takes a file"; seen_file="$2"; shift 2 ;;
    --until-sign) until_sign=1; shift ;;
    --extend) extend=1; shift ;;
    --timeout-sec) timeout="${2:-}"; shift 2 ;;
    --settle-sec) settle="${2:-}"; shift 2 ;;
    --poll-sec) poll="${2:-}"; shift 2 ;;
    -*) die_usage "$usage" "unknown flag $1" ;;
    *) if [ -z "$repo" ]; then repo="$1"; elif [ -z "$num" ]; then num="$1"; else die_usage "$usage" "unexpected argument $1"; fi; shift ;;
  esac
done
[ -n "$repo" ] && [ -n "$num" ] || die_usage "$usage"
[ "$until_sign" -eq 0 ] || [ -n "$watch_sha" ] || die_usage "$usage" "--until-sign needs --watch"
[ "$extend" -eq 0 ] || { [ -n "$watch_sha" ] && [ -n "$seen_file" ]; } || die_usage "$usage" "--extend needs --watch and --seen"
# The watch does bash arithmetic on these, which takes whole numbers only and
# reads a leading 0 as octal, so each is checked here and read in base 10.
for flag in settle timeout poll; do
  value="${!flag}"
  [[ "$value" =~ ^[0-9]+$ ]] || die_usage "$usage" "--$flag-sec takes whole seconds: $value"
  printf -v "$flag" '%d' "$((10#$value))"
done
[ "$extend" -eq 0 ] || [ ! -f "$seen_file" ] || ! grep -q '^clock extend ' "$seen_file" || die_usage "$usage" "--extend is once per round, and $seen_file already holds one"

owner="${repo%%/*}"; name="${repo##*/}"
url="https://github.com/$repo/pull/$num"  # gh pr view's URL replaces it once read

# gh_out <args>, the shared one: gh's answer in `out`; when it fails, its
# last error line in `err` and return 1.
. "$here/../../../core/github/gh.sh"

# gh_failed <err>: the BLOCKED verdict for a gh call that failed.
gh_failed() { printf 'BLOCKED %s\ngh failed: %s\n' "$url" "$1"; exit 1; }

# failed_poll: after a failed read in the watch, the BLOCKED verdict on an
# expired login or past the watch's deadline; else a wait before the next try.
failed_poll() {
  [[ "$err" != *"HTTP 401"* ]] || gh_failed "$err"
  [ "$(now)" -lt "$deadline" ] || gh_failed "$err; still failing when the watch's $timeout s limit passed"
  nap
}

# nap: wait --poll-sec, or only the time left when the deadline comes first.
# A gh call that hangs still runs past it: stock macOS has no `timeout`.
nap() {
  local left=$((deadline - $(now)))
  sleep "$((left < poll ? left : poll))"
}

# now: the wall clock in seconds, which a later run reads the same way.
now() { date +%s; }

# add_clock <start|extend>: a `clock <kind> <now>` line, kept in `seen` and in
# the --seen file, so a later watch on the file reads its window.
add_clock() {
  local line
  line="clock $1 $(now)"
  seen+=$'\n'"$line"
  [ -z "$seen_file" ] || printf '%s\n' "$line" >> "$seen_file"
}

# Both jq programs below read a check's state by this one rule. A workflow
# check's URL holds its run id, which GitHub hands out in order, so the highest
# is the newest run, whenever each started or ended. latest($m) keeps, for each
# workflow check, one per workflow file, run id to file id in $m, and name,
# every job of its newest run: two jobs of one run may share a name. A run that
# $m lacks counts as a file of its own.
# shellcheck disable=SC2016 # jq text, not shell
states='def st: (.state // .conclusion // .status // "UNKNOWN") | ascii_upcase;
  def red: ["FAILURE","ERROR","TIMED_OUT","CANCELLED","ACTION_REQUIRED","STARTUP_FAILURE"];
  def green: ["SUCCESS","NEUTRAL","SKIPPED"];
  def run_id: .detailsUrl // "" | capture("/actions/runs/(?<r>[0-9]+)/job/[0-9]+") | .r | tonumber;
  def from_workflow: .__typename == "CheckRun" and (.workflowName // "") != "" and ([run_id] | length > 0);
  def file($m): run_id | tostring | $m[.] // "run \(.)";
  def latest($m): (map(select(from_workflow)) | group_by([.workflowName, .name, file($m)])
    | map((map(run_id) | max) as $r | map(select(run_id == $r))) | add // [])
    + map(select(from_workflow | not));
  def clash: [.statusCheckRollup[]? | select(from_workflow)] | group_by([.workflowName, .name])
    | any(.[]; map(run_id) | unique | length > 1);'

# pr_facts: sets facts, one KEY=value per line, read only through get. Keys:
# URL STATE DRAFT SHA MERGEABLE MERGE_STATE REVIEW_DECISION CHECKS_RED
# CHECKS_PENDING CHECKS_GREEN RED_NAMES PENDING_NAMES REQUIRED_MISSING. The
# CHECKS_* counts cover the jobs of the newest run of each workflow check on
# the head, one run per workflow file and name, and every other status and
# check, since nothing else tells two of them apart. The *_NAMES list the red and the pending ones, comma
# separated. REQUIRED_MISSING lists, comma separated, the checks that the base
# branch requires (branch protection and rulesets) and the head does not have
# at all. It also sets reds, one tab-separated line per red check: key, name,
# workflow, state, url. A failed gh call sets err, returns 1.
pr_facts() {
  local json base prot rules files
  gh_out pr view "$num" --repo "$repo" --json url,state,isDraft,baseRefName,headRefOid,mergeable,mergeStateStatus,reviewDecision,statusCheckRollup || return 1
  json="$out"
  # Both read with plain read access; a repo with neither gives []. One path
  # segment: a slash in the branch name is sent as %2F.
  base="$(jq -r '.baseRefName | @uri' <<<"$json")"
  gh_out api "repos/$repo/branches/$base" -q '.protection.required_status_checks.contexts // []' || return 1
  prot="$out"
  # A private repo on a free plan can have no rulesets: GitHub answers 403
  # "Upgrade to GitHub <plan> or make this repository public to enable this
  # feature." there, not []. The plan name differs for a user and an org, and
  # GitHub gives no error code for it, so the text is matched.
  if gh_out api "repos/$repo/rules/branches/$base" -q '[.[] | select(.type == "required_status_checks") | .parameters.required_status_checks[].context]'; then
    rules="$out"
  elif [[ "$err" == *"make this repository public to enable this feature"* ]]; then
    rules='[]'
  else
    return 1
  fi
  # Two runs of a workflow check may come from two workflow files with the same
  # name, so only then are the head's runs asked which file each came from.
  files='{}'
  if [ "$(jq "$states"'clash' <<<"$json")" = true ]; then
    gh_out api "repos/$repo/actions/runs?head_sha=$(jq -r .headRefOid <<<"$json")&per_page=100" --paginate \
      -q '[.workflow_runs[] | {key: (.id | tostring), value: .workflow_id}] | from_entries' || return 1
    files="$(jq -s 'add // {}' <<<"$out")"
  fi
  facts="$(jq -r --argjson prot "$prot" --argjson rules "$rules" --argjson m "$files" "$states"'
    def all: [.statusCheckRollup[]?] | latest($m);
    def is_red: st as $s | red | index($s);
    def is_pending: st as $s | (red + green) | index($s) | not;
    "URL=\(.url)",
    "STATE=\(.state)",
    "DRAFT=\(.isDraft)",
    "SHA=\(.headRefOid)",
    "MERGEABLE=\(.mergeable)",
    "MERGE_STATE=\(.mergeStateStatus)",
    "REVIEW_DECISION=\(.reviewDecision // "")",
    "CHECKS_RED=" + ([all[] | select(is_red)] | length | tostring),
    "CHECKS_PENDING=" + ([all[] | select(is_pending)] | length | tostring),
    "CHECKS_GREEN=" + ([all[] | select(st as $s | green | index($s))] | length | tostring),
    "RED_NAMES=" + ([all[] | select(is_red) | .context // .name] | join(", ")),
    "PENDING_NAMES=" + ([all[] | select(is_pending) | .context // .name] | join(", ")),
    "REQUIRED_MISSING=" + ([.statusCheckRollup[]? | .context // .name] as $have
      | ($prot + $rules) | unique | map(select(. as $c | $have | index($c) | not)) | join(","))
  ' <<<"$json")"
  reds="$(jq -r --argjson m "$files" "$states"'
    [.statusCheckRollup[]?] | latest($m) | .[] | st as $s | select(red | index($s))
    | (.detailsUrl // .targetUrl // "" | if . == "" then "-" else . end) as $u
    | (.context // .name) as $n
    | [(if $u == "-" then $n else $u end), $n, (.workflowName // "" | if . == "" then "-" else . end), $s, $u]
    | @tsv
  ' <<<"$json")"
}
get() { awk -F= -v k="$1" '$1==k {sub(/^[^=]*=/, ""); print; exit}' <<<"$facts"; }

# open_threads: sets threads, `OPEN=<n>` first, then one line per thread that
# waits for the author. A failed gh call sets err, returns 1.
open_threads() {
  local q all page after
  # shellcheck disable=SC2016 # the $ names are GraphQL variables
  q='query($o:String!,$r:String!,$n:Int!,$after:String){repository(owner:$o,name:$r){pullRequest(number:$n){reviewThreads(first:100,after:$after){pageInfo{hasNextPage endCursor}nodes{id isResolved path line opener:comments(first:1){nodes{body}}latest:comments(last:1){nodes{author{login}}}}}}}}'
  all='[]'; after=""
  while :; do
    gh_out api graphql -f query="$q" -F o="$owner" -F r="$name" -F n="$num" ${after:+-F after="$after"} -q '.data.repository.pullRequest.reviewThreads' || return 1
    page="$out"
    all="$(jq -c --argjson p "$page" '. + $p.nodes' <<<"$all")"
    [ "$(jq -r '.pageInfo.hasNextPage' <<<"$page")" = "true" ] || break
    after="$(jq -r '.pageInfo.endCursor' <<<"$page")"
  done
  threads="$(jq -r --arg me "$me" '
    [ .[] | select(.isResolved | not)
          | .latest.nodes[0] as $l
          | select($l.author.login != $me) ]
    | "OPEN=\(length)",
      (.[] | "\(.id) \(.path):\(.line // "-") last=\(.latest.nodes[0].author.login) :: \(.opener.nodes[0].body | gsub("<!--[^>]*-->"; "") | gsub("\\s+"; " ") | .[:120])")
  ' <<<"$all")"
}

# clean: a jq filter that makes a comment body one short line: HTML comments
# and tags go, whitespace collapses, 120 characters at most.
# shellcheck disable=SC2016 # jq text, not shell
clean='def clean: (. // "") | gsub("\\s+"; " ") | gsub("<!--.*?-->"; "") | gsub("<[^>]*>"; "")
  | gsub("\\s+"; " ") | ltrimstr(" ") | rtrimstr(" ") | .[:120];'

# pr_signs: sets signs, one tab-separated line per issue comment, review, and
# emoji on the PR from anyone but --me: its key; for a comment, the prefix an
# earlier version of it has in seen, else `-`; the part of its line before the
# new or edited word; and the part after. A comment's key holds its
# updated_at, so an edit is a new key. A failed gh call sets err, returns 1.
pr_signs() {
  local comments reviews reactions
  gh_out api "repos/$repo/issues/$num/comments" --paginate || return 1
  comments="$out"
  gh_out api "repos/$repo/pulls/$num/reviews" --paginate || return 1
  reviews="$out"
  gh_out api "repos/$repo/issues/$num/reactions" --paginate || return 1
  reactions="$out"
  signs="$(
    jq -s -r --arg me "$me" "$clean"'
      add // [] | .[] | select(.user.login != $me)
      | ["comment \(.id) \(.updated_at)", "comment \(.id) ", "comment \(.user.login)",
         "\(.id) · \(.updated_at) :: \(.body | clean)"] | @tsv
    ' <<<"$comments"
    jq -s -r --arg me "$me" "$clean"'
      add // [] | .[] | select(.user.login != $me)
      | ["review \(.id)", "-", "review \(.user.login) · \(.state)",
         "\(.id) · \(.submitted_at) :: \(.body | clean)"] | @tsv
    ' <<<"$reviews"
    jq -s -r --arg me "$me" '
      add // [] | .[] | select(.user.login != $me)
      | ["reaction \(.id)", "-", "reaction \(.user.login) · \(.content)", "\(.created_at)"] | @tsv
    ' <<<"$reactions"
  )"
}

# failed_step <url>: the first failed step of the Actions job the URL names,
# or `-`.
failed_step() {
  local job
  [[ "$1" =~ /actions/runs/[0-9]+/job/([0-9]+) ]] || { echo -; return; }
  job="${BASH_REMATCH[1]}"
  if gh_out api "repos/$repo/actions/jobs/$job" -q '[.steps[]? | select(.conclusion == "failure") | .name][0] // "-"'; then
    printf '%s\n' "${out:--}"
  else
    echo -
  fi
}

# mark_seen <key>: 1 when the key was printed before, else adds it to seen,
# the keys printed so far, and to the --seen file, notes in printed that this
# poll printed a line, and returns 0.
mark_seen() {
  grep -Fxq -- "$1" <<<"$seen" && return 1
  seen+=$'\n'"$1"
  printed=1
  [ -z "$seen_file" ] || printf '%s\n' "$1" >> "$seen_file"
}

# print_reds, print_threads, and print_signs: each red check, waiting thread,
# or sign not printed yet, one line each.
print_reds() {
  local key name workflow state link
  while IFS=$'\t' read -r key name workflow state link; do
    [ -n "$key" ] || continue
    mark_seen "red $key" || continue
    printf 'RED %s · workflow %s · step %s · %s · %s\n' "$name" "$workflow" "$(failed_step "$link")" "$state" "$link"
  done <<<"$reds"
}
print_threads() {
  local id line
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    id="${line%% *}"
    mark_seen "thread $id" || continue
    printf 'THREAD %s\n' "$line"
  done < <(tail -n +2 <<<"$threads")
}
print_signs() {
  local key prior head tail word
  while IFS=$'\t' read -r key prior head tail; do
    [ -n "$key" ] || continue
    word=""
    if [ "$prior" != - ]; then
      word="new · "
      [[ $'\n'"$seen" != *$'\n'"$prior"* ]] || word="edited · "
    fi
    mark_seen "$key" || continue
    printf 'SIGN %s · %s%s\n' "$head" "$word" "$tail"
  done <<<"$signs"
}

if [ -z "$me" ]; then gh_out api user -q .login || gh_failed "$err"; me="$out"; fi

if [ -n "$watch_sha" ]; then
  seen=""; printed=0
  if [ -n "$seen_file" ] && [ -f "$seen_file" ]; then seen="$(cat "$seen_file")"; fi
  if { [ "$until_sign" -eq 0 ] && [ "$extend" -eq 0 ]; } || ! grep -q '^clock start ' <<<"$seen"; then
    add_clock start
  fi
  [ "$extend" -eq 0 ] || add_clock extend
  start="$(awk '$1 == "clock" && $2 == "start" {s = $3} END {print s}' <<<"$seen")"
  window="$(awk '$1 == "clock" {w = $3} END {print w}' <<<"$seen")"
  deadline=$((window + timeout))
  # Wait for the checks to start: one not posted yet cannot be seen, so an early read calls the PR ready too soon.
  settle_left=$((start + settle - $(now)))
  sleep "$((settle_left > 0 ? settle_left : 0))"
  while :; do
    # A failed thread list must not hold back the red checks already read.
    if pr_facts && { print_reds; open_threads && pr_signs; }; then
      print_threads
      print_signs
      [ "$(get SHA)" = "$watch_sha" ] || break
      if [ "$until_sign" -eq 1 ]; then
        [ "$printed" -eq 0 ] || break
      else
        [ "$(get CHECKS_PENDING)" != "0" ] || break
      fi
      [ "$(now)" -lt "$deadline" ] || break
      nap
    else
      failed_poll
    fi
  done
fi
facts=""
for _ in 1 2 3 4; do
  until pr_facts; do [ -n "$watch_sha" ] || gh_failed "$err"; failed_poll; done
  grep -q '^MERGE_STATE=UNKNOWN$' <<<"$facts" || break
  sleep 5
done
url="$(get URL)"
sha7="$(get SHA | cut -c1-7)"

until open_threads; do [ -n "$watch_sha" ] || gh_failed "$err"; failed_poll; done
open="$(head -1 <<<"$threads" | cut -d= -f2)"

# blocked <reason> / waiting <reason>: add a reason, in check order.
why=(); has_blocked=0; has_waiting=0; merge_blocked=0; approval=0
blocked() { why+=("$1"); has_blocked=1; }
waiting() { why+=("$1"); has_waiting=1; }

[ "$(get STATE)" = "OPEN" ] || blocked "state is $(get STATE)"
# A push after the watched sha: its checks are new, so the pending ones
# are not a timeout. The caller pulls and watches the new head.
[ -z "$watch_sha" ] || [ "$(get SHA)" = "$watch_sha" ] || waiting "head moved to $sha7"
[ "$(get DRAFT)" != "true" ] || blocked "draft"
checks=$(( $(get CHECKS_RED) + $(get CHECKS_PENDING) + $(get CHECKS_GREEN) ))
[ "$checks" -ne 0 ] || waiting "no checks on $sha7 yet"
[ "$open" = "0" ] || blocked "$open review thread(s) wait for the author"
case "$(get MERGEABLE)" in
  MERGEABLE) ;;
  UNKNOWN) waiting "mergeable is UNKNOWN" ;;
  *) blocked "mergeable is $(get MERGEABLE)" ;;
esac
case "$(get MERGE_STATE)" in
  CLEAN|HAS_HOOKS|BEHIND) ;;
  DRAFT) ;;  # the draft line says it
  BLOCKED) merge_blocked=1 ;;
  UNKNOWN) waiting "merge state is UNKNOWN" ;;
  *) blocked "merge state is $(get MERGE_STATE)" ;;
esac
[ "$(get CHECKS_RED)" = "0" ] || blocked "$(get CHECKS_RED) check(s) red: $(get RED_NAMES)"
[ "$(get CHECKS_PENDING)" = "0" ] || waiting "$(get CHECKS_PENDING) check(s) pending: $(get PENDING_NAMES)"
# A required check not posted yet may still come while a check runs, or
# before anything at all has posted.
if [ -n "$(get REQUIRED_MISSING)" ]; then
  missing="required check(s) not posted: $(get REQUIRED_MISSING | sed 's/,/, /g')"
  if [ "$(get CHECKS_PENDING)" != "0" ] || [ "$checks" -eq 0 ]; then
    waiting "$missing"
  else
    blocked "$missing"
  fi
fi
[ "$(get REVIEW_DECISION)" != "CHANGES_REQUESTED" ] || blocked "changes requested"

# BLOCKED with no other reason: a missing approval is the one thing a person
# still owes, so that is ready; anything else blocks unseen.
if [ "$merge_blocked" -eq 1 ] && [ "${#why[@]}" -eq 0 ]; then
  if [ "$(get REVIEW_DECISION)" = "REVIEW_REQUIRED" ]; then approval=1; else blocked "merge state is BLOCKED"; fi
fi

if [ "$has_blocked" -eq 1 ]; then verdict="BLOCKED $url"; code=1
elif [ "$has_waiting" -eq 1 ]; then verdict="WAITING $url"; code=2
elif [ "$approval" -eq 1 ]; then verdict="READY $url (waiting for approval)"; code=0
else verdict="READY $url"; code=0
fi
if [ "$code" -eq 0 ]; then
  reason="checks: $(get CHECKS_GREEN) green on $(get SHA) · open threads: $open · merge state: $(get MERGE_STATE)"
else
  reason="$(IFS=';'; printf '%s' "${why[*]}" | sed 's/;/; /g')"
fi

printf '%s\n%s\n' "$verdict" "$reason"
tail -n +2 <<<"$threads"
exit "$code"
