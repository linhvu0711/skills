# labels.sh: the label rule, the issue-kind rule, the allow-lists, and the
# analysis row that the Router, the label writer answer-label.sh, run-in-t3's
# kickoff.sh, and the orchestrator's script share. Source it; it defines values and functions and
# runs nothing.

route_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$route_dir/../github/gh.sh"

#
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

# issue_kind <issue json>: the issue's kind from its labels, in lower case,
# the first that holds: task (a manual label), bug, seed, `ticket <size>` (its
# first size label, by size_of), ticket (ready-to-build and no size label),
# else unlabeled. The Router routes by it, and the orchestrator's card chip
# shows it, so the two never read a label apart.
issue_kind() {
  local labels lab size=""
  labels="$(jq -r '(.labels.nodes // [])[].name | ascii_downcase' <<<"$1")"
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

# difficulty_of <issue json>: the highest of its labels difficulty/easy,
# difficulty/medium, and difficulty/hard, in lower case, by place on
# difficulty_list, else nothing.
difficulty_of() {
  local labels level found=""
  labels="$(jq -r '(.labels.nodes // [])[].name | ascii_downcase' <<<"$1")"
  for level in ${difficulty_list//|/ }; do
    if grep -qxF "difficulty/$level" <<<"$labels"; then found="$level"; fi
  done
  printf '%s' "$found"
}

# difficulty_level <unknowns> <stakes>, each low or high: easy for both low,
# medium for one high, hard for both high (../github/issue-rules.md § Difficulty).
difficulty_level() {
  local highs=0
  if [ "$1" = high ]; then highs=$((highs + 1)); fi
  if [ "$2" = high ]; then highs=$((highs + 1)); fi
  case "$highs" in 0) echo easy ;; 1) echo medium ;; 2) echo hard ;; esac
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

# answer_label <owner/repo> <answer> [<size>]: the label an answer to a
# proposal writes on the issue, so no skill guesses it again: bug for
# triage, seed for grill, manual for task, and for ship the repo's saved size
# label. With no saved map, the first of the repo's GitHub labels that names
# the size, or size/<size> when none does. Nothing for the rest.
# Returns 1, with `stop:` on stderr, when python3, jq, or gh is not
# installed, when the saved size labels cannot be read, or when the repo's
# labels cannot be read.
answer_label() {
  local conv c rc l out err status
  case "$2" in
    triage) echo bug ;;
    grill) echo seed ;;
    task) echo manual ;;
    ship)
      for c in python3 jq gh; do
        command -v "$c" >/dev/null || { printf 'stop: %s is not installed\n' "$c" >&2; return 1; }
      done
      rc=0; conv="$(python3 "$route_dir/../github/issue_conventions.py" get "$1")" || rc=$?
      case "$rc" in
        0) jq -r --arg z "$3" '.size[$z] // "size/\($z)"' <<<"$conv" ;;
        3)  # MISS: the repo has no size labels saved
          gh_out label list --repo "$1" --limit 200 --json name -q '.[].name' \
            || { printf 'stop: could not read the labels of %s: %s\n' "$1" "$err" >&2; return 1; }
          while IFS= read -r l; do
            if [ "$(size_of "$l")" = "$3" ]; then echo "$l"; return 0; fi
          done <<<"$out"
          echo "size/$3" ;;
        *) printf 'stop: could not read the saved size labels of %s (exit %s)\n' "$1" "$rc" >&2; return 1 ;;
      esac ;;
  esac
}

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
