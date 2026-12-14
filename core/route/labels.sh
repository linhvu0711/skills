# labels.sh: the label rule, the issue-kind rule, the allow-lists, the
# analysis row, and the issue reader that the Router, the label writer
# answer-label.sh, run-in-t3's kickoff.sh, and the orchestrator's script share.
# An issue's labels come from the Label store, ../github/label_store.py, as a
# list of names. Source it; it defines values and functions and runs nothing.
# read_repo needs ../github/gh.sh sourced too.

labels_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

# size_of <label>: XS, S, M, L, XL, or XXL when the label names a size, matched
# loosely (`size/S`, `Size: Medium`, `effort-large`, `Size: S (10-29)`),
# else nothing. Only a line range such as `10-29` or `10–29` drops; every other digit
# stays, so a severity label such as `S1` or `S-1` names no size.
size_of() {
  case "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/(size|scope|effort)//g; s/[0-9]+ *(-|–) *[0-9]+//g; s/[^a-z0-9]//g')" in
    xs|xsmall|extrasmall) echo XS ;;
    s|small) echo S ;;
    m|med|medium) echo M ;;
    l|large) echo L ;;
    xl|xlarge|extralarge) echo XL ;;
    xxl|xxlarge|extraextralarge) echo XXL ;;
  esac
}

# issue_kind <issue json>: the issue's kind from its store labels, in lower case,
# the first that holds: task (a manual label), bug, seed, `ticket <size>` (its
# first size label, by size_of), ticket (ready-to-build and no size label),
# else unlabeled. The Router routes by it, and the orchestrator's card chip
# shows it, so the two never read a label apart.
issue_kind() {
  local labels lab size=""
  labels="$(jq -r '(.labels // [])[] | ascii_downcase' <<<"$1")"
  if grep -qxF manual <<<"$labels"; then echo task; return; fi
  if grep -qxF bug <<<"$labels"; then echo bug; return; fi
  if grep -qxF seed <<<"$labels"; then echo seed; return; fi
  while IFS= read -r lab; do
    [ -n "$size" ] || size="$(size_of "$lab")"
  done <<<"$labels"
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
# The steps a user may pick by name, as "triage it", over the labels.
pick_list='triage|grill|ready-pr'
# A ticket may be any size, XXL too (docs/adr/0081-a-ticket-is-cut-by-its-goal-never-by-its-size.md).
size_list='XS|S|M|L|XL|XXL'
# The words a proposal and an answer name a step by.
route_list='grill|triage|ship|ready-pr|task|close|cut'

# The analysis row: the model the Router gives every step, and the effort it
# gives /grill and /triage.
analysis_model=opus
analysis_effort=high

# The ship row: a /ship of a small size runs on this model, and falls back
# to the analysis model.
small_ship_sizes='XS|S|M'
small_ship_model=gemini-4-neon

# label_spec <label>: the color, then the description, one per line, that
# an answer label the repo lacks is made with, per ../github/issue-rules.md
# § Repo convention, capture's seed and bug, and the difficulty labels of
# § Difficulty. A size label of any name, XS to XXL, gets its size's row.
# Nothing for another label.
label_spec() {
  case "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" in
    manual) printf '%s\n' 6E7781 "Work in a platform outside the repo; /complete-task drives it" ;;
    seed) printf '%s\n' C5DEF5 "Captured idea. Not triaged. May be dropped." ;;
    bug) printf '%s\n' 8250DF "Seen broken. Not triaged. Becomes a fix ticket through file-issue." ;;
    difficulty/easy) printf '%s\n' F4C2E0 "Easy: Unknowns and Stakes both low" ;;
    difficulty/medium) printf '%s\n' E26FB4 "Medium: Unknowns or Stakes high" ;;
    difficulty/hard) printf '%s\n' A8236F "Hard: Unknowns and Stakes both high" ;;
    *)
      case "$(size_of "$1")" in
        XS) printf '%s\n' BFDADC "0-9 changed lines" ;;
        S) printf '%s\n' 7FC8CC "10-29 changed lines" ;;
        M) printf '%s\n' 3FA9B0 "30-99 changed lines" ;;
        L) printf '%s\n' 1B7A82 "100-499 changed lines" ;;
        XL) printf '%s\n' 0F5C62 "500-999 changed lines" ;;
        XXL) printf '%s\n' 0A3F44 "1,000+ changed lines" ;;
      esac ;;
  esac
}

# one_of <list> <word>: true when <word> is on the |-list.
one_of() { [[ "$2" =~ ^($1)$ ]]; }

# spelled <list>: the |-list as words for a message, as `a, b, or c`.
spelled() { printf '%s' "$1" | sed -E 's/\|([^|]*)$/, or \1/; s/\|/, /g'; }
