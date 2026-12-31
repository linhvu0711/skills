# labels.sh: the label rule, the issue-kind and type rules, the allow-lists, and
# the issue reader that the Router, job-model.sh, the writers answer-label.sh
# and rate.sh, line.sh, run-in-t3's kickoff.sh, and the orchestrator's script
# share.
# An issue's labels come from the Label store, ../github/label_store.py, as a
# list of names. Source it; it defines values and functions and runs nothing.
# read_repo needs ../github/gh.sh sourced too, and size_arg, answer_size, and
# one_issue need ../die.sh.

labels_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

# issue_kind <issue json>: the issue's kind from its store labels, in lower case,
# the first that holds: task (a manual label), bug, seed, `ticket <size>` (its
# first label size/<x> with <x> on size_list), ticket (ready-to-build and no
# size label), else unlabeled. The Router routes by it, and the orchestrator's
# card chip shows it, so the two never read a label apart.
issue_kind() {
  local labels size
  labels="$(jq -r '(.labels // [])[] | ascii_downcase' <<<"$1")"
  if grep -qxF manual <<<"$labels"; then echo task; return; fi
  if grep -qxF bug <<<"$labels"; then echo bug; return; fi
  if grep -qxF seed <<<"$labels"; then echo seed; return; fi
  size="$(jq -r --arg sizes "$size_list" 'first((.labels // [])[] | ascii_upcase | select(startswith("SIZE/")) | ltrimstr("SIZE/")
    | select(IN($sizes | split("|")[])))' <<<"$1")"
  if [ -n "$size" ]; then echo "ticket $size"; return; fi
  if grep -qxF ready-to-build <<<"$labels"; then echo ticket; return; fi
  echo unlabeled
}

# difficulty_of <issue json>: the highest of its store labels difficulty/easy,
# difficulty/medium, and difficulty/hard, in lower case, by place on
# difficulty_list, else nothing.
difficulty_of() {
  local labels level found=""
  labels="$(jq -r '(.labels // [])[] | ascii_downcase' <<<"$1")"
  for level in ${difficulty_list//|/ }; do
    if grep -qxF "difficulty/$level" <<<"$labels"; then found="$level"; fi
  done
  printf '%s' "$found"
}

# type_of <issue json>: a ticket's type, the scripts' half of
# ../github/issue-rules.md § Types: its store label type/<type>, else its
# title's leading word, `[fix] x` or `fix(scope): x`, when type_list has it,
# with bug read as fix, else nothing.
type_of() {
  jq -r --arg types "$type_list" '
    first((.labels // [])[] | ascii_downcase | select(startswith("type/")) | ltrimstr("type/"))
    // (.title | (capture("^\\[(?<t>[A-Za-z]+)\\]") // capture("^(?<t>[A-Za-z]+)(\\([^)]*\\))?!?:") // {t: ""}).t
        | ascii_downcase | if . == "bug" then "fix" else . end
        | select(IN($types | split("|")[])))' <<<"$1"
}

# read_repo <owner/repo> <fields> <n>...: the issues of one repo in one
# GraphQL call, each with <fields>, and `labels` set to its names in the Label
# store. Return 0 with one JSON object keyed by number in `out`, an issue
# GitHub lacks null. Else return 1 with gh's or the store's last error line in
# `err`. The store's warnings, such as a sweep that failed, go to stderr.
read_repo() {
  local repo="$1" fields="$2" q="" n issues f rc=0
  shift 2
  for n in "$@"; do q="$q i$n: issue(number: $n) { ...F }"; done
  # shellcheck disable=SC2016 # the $ names are GraphQL variables
  gh_out api graphql -f query='query($o: String!, $r: String!) { repository(owner: $o, name: $r) {'"$q"' } } fragment F on Issue { '"$fields"' }' \
    -F o="${repo%/*}" -F r="${repo#*/}" || return 1
  issues="$out"
  if ! command -v python3 >/dev/null; then err="python3 is not installed"; return 1; fi
  f="$(mktemp)"
  out="$(python3 "$labels_dir/../github/label_store.py" show "$repo" "$@" 2>"$f")" || rc=$?
  if [ "$rc" -ne 0 ]; then
    err="$(awk 'NF {l = $0} END {print l}' "$f")"; rm -f "$f"
    [ -n "$err" ] || err="label_store.py exited $rc"
    return 1
  fi
  cat "$f" >&2; rm -f "$f"
  out="$(jq -c --argjson s "$out" '.data.repository
    | with_entries(.key |= ltrimstr("i") | if .value == null then . else .value.labels = $s[.key] end)' <<<"$issues")"
}

# difficulty_level <unknowns> <stakes>, each low or high: easy for both low,
# medium for one high, hard for both high (../github/issue-rules.md § Difficulty).
difficulty_level() {
  local highs=0
  if [ "$1" = high ]; then highs=$((highs + 1)); fi
  if [ "$2" = high ]; then highs=$((highs + 1)); fi
  case "$highs" in 0) echo easy ;; 1) echo medium ;; 2) echo hard ;; esac
}

# size_total <size>...: the size of the work of several tickets: the middle
# of each size's band added up, then banded by ../sizing/size.py, which holds
# the scale. A word that is not on size_list makes the total unknown: nothing.
size_total() {
  local s sum=0
  for s in "$@"; do
    # The middle of each band of ../sizing/size.md.
    case "$s" in
      XS) sum=$((sum + 5)) ;; S) sum=$((sum + 20)) ;; M) sum=$((sum + 65)) ;;
      L) sum=$((sum + 300)) ;; XL) sum=$((sum + 750)) ;; XXL) sum=$((sum + 1000)) ;;
      *) return 0 ;;
    esac
  done
  python3 "$(dirname "${BASH_SOURCE[0]}")/../sizing/size.py" --lines "$sum"
}

# The allow-lists, each a |-list.
effort_list='low|medium|high|xhigh|max'
ship_mode_list='review|ready|merge'
# A ticket's Difficulty, lowest first.
difficulty_list='easy|medium|hard'
# A ticket's types, the ones ../github/issue-rules.md § Types says when to use.
type_list='feat|fix|docs|refactor|perf|test|chore|spike|task'
# The main jobs: the steps a thread runs.
step_list='ship|triage|grill|ready-pr|complete-task'
# The steps a user may pick by name, as "triage it", over the labels.
pick_list='triage|grill|ready-pr'
# The steps a text, a problem or an idea with no issue, may start.
text_list='ship|triage|grill'
# A ticket may be any size, XXL too (docs/adr/0081-a-ticket-is-cut-by-its-goal-never-by-its-size.md).
size_list='XS|S|M|L|XL|XXL'
# The words a proposal and an answer name a step by.
route_list='grill|triage|ship|ready-pr|task|close|cut'

# one_of <list> <word>: true when <word> is on the |-list.
one_of() { [[ "$2" =~ ^($1)$ ]]; }

# spelled <list>: the |-list as words for a message, as `a, b, or c`.
spelled() { printf '%s' "$1" | sed -E 's/\|([^|]*)$/, or \1/; s/\|/, /g'; }

lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
upper() { printf '%s' "$1" | tr '[:lower:]' '[:upper:]'; }

# size_arg <usage> <flag> <given> [<also>]: the size a flag was given, in upper
# case; stops on a word that is not on size_list. <also> is a word the caller
# takes beside the sizes, for the message.
size_arg() {
  local size
  size="$(upper "$3")"
  one_of "$size_list" "$size" || die_usage "$1" "$2 must be $(spelled "$size_list${4:+|$4}"), got: ${3:-nothing}"
  printf '%s' "$size"
}

# answer_size <usage> <answer> <size>: stops on a ship answer with no size, and
# on a size with any other answer.
answer_size() {
  [ "$2" != ship ] || [ -n "$3" ] || die_usage "$1" "a ship answer needs --size $size_list"
  [ -z "$3" ] || [ "$2" = ship ] || die_usage "$1" "--size goes only with a ship answer"
}

# one_issue <usage>: stdin, when it is one issue as JSON; stops when it is not.
one_issue() {
  local issue
  issue="$(cat)"
  jq -e 'type == "object" and has("number") and has("state")' <<<"$issue" >/dev/null 2>&1 \
    || die_usage "$1" "stdin must be one issue as JSON"
  printf '%s\n' "$issue"
}

# store_labels <name> <label_store.py words>...: one write to the Label store.
# One that fails prints `not labeled <name>: <why>` and returns 1.
store_labels() {
  local name="$1" e
  shift
  e="$(python3 "$labels_dir/../github/label_store.py" "$@" 2>&1 >/dev/null)" && return
  e="$(tail -1 <<<"$e")"
  printf 'not labeled %s: %s\n' "$name" "${e#stop: }"
  return 1
}
