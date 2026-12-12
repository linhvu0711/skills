#!/usr/bin/env bash
# answer-label.sh: the label writer. It writes the user's answer to a
# Proposal on the issue as the label that fits, so no skill guesses the step
# again: it picks the label (answer_label below), asks the Router
# whether the issue's labels route it already, and when they do not, adds
# the label and takes off the old one the caller names, in one edit
# (edit-labels.sh). run-in-t3's kickoff.sh and the orchestrator write an
# answer this way.
#
# Usage: answer-label.sh <owner/repo> <answer> [--size XS|S|M|L|XL|XXL] [--remove <label>] [--name <text>] < <issue json>
#
# <answer> is skip or a word of route_list in labels.sh, and --size goes
# with ship only. --remove is a label the caller owns and the answer
# replaces, such as the label of an earlier answer. --name is how the line
# names the issue, #<number> when not given.
#
# stdin: one issue as the Router reads it. The old label does not count
# when the Router reads it, since the edit takes it off.
#
# Exit 0: one JSON line, {wrote, label, line}. wrote is true when the edit
# ran; label is the answer's label, or null when it has none; line is what
# the caller prints, or null when there is no label to add or take off:
#   labeled <name> <label>[, took off <old>][ (made the label)]
#   took <old> off <name>
#   not labeled <name>: its labels route it: <the Router's reason>
#   not labeled <name>: <why>, when the label pick or the edit failed
# Exit 1: jq is not installed, or the Router failed, its `stop:` on stderr.
# Exit 64: a wrong command line, or stdin that is not one issue, with the
# usage after the reason on stderr.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=labels.sh
. "$here/labels.sh"
. "$here/../github/gh.sh"
. "$here/../die.sh"
usage="usage: answer-label.sh <owner/repo> <skip|$route_list> [--size $size_list] [--remove <label>] [--name <text>] < <issue json>"

command -v jq >/dev/null || die "jq is not installed"

[ $# -ge 2 ] || die_usage "$usage"
slug="$1"; answer="$2"; shift 2
[[ "$slug" =~ ^[^/[:space:]]+/[^/[:space:]]+$ ]] || die_usage "$usage" "first argument must be <owner/repo>, got: $slug"
one_of "skip|$route_list" "$answer" || die_usage "$usage" "the answer must be $(spelled "skip|$route_list"), got: $answer"
size=""; old=""; name=""
while [ $# -gt 0 ]; do
  case "$1" in
    --size)
      size="$(printf '%s' "${2:-}" | tr '[:lower:]' '[:upper:]')"
      one_of "$size_list" "$size" || die_usage "$usage" "--size must be $(spelled "$size_list"), got: ${2:-nothing}"
      shift 2 ;;
    --remove) [ -n "${2:-}" ] || die_usage "$usage" "--remove needs a label"; old="$2"; shift 2 ;;
    --name) [ -n "${2:-}" ] || die_usage "$usage" "--name needs text"; name="$2"; shift 2 ;;
    *) die_usage "$usage" "unexpected argument: $1" ;;
  esac
done
[ "$answer" != ship ] || [ -n "$size" ] || die_usage "$usage" "a ship answer needs --size $size_list"
[ -z "$size" ] || [ "$answer" = ship ] || die_usage "$usage" "--size goes only with a ship answer"

issue="$(cat)"
jq -e 'type == "object" and has("number") and has("state")' <<<"$issue" >/dev/null 2>&1 \
  || die_usage "$usage" "stdin must be one issue as JSON"
number="$(jq -r .number <<<"$issue")"
[ -n "$name" ] || name="#$number"

errf="$(mktemp)"; trap 'rm -f "$errf"' EXIT

# reply <wrote> <label> <line>: the one JSON line, with "" as null.
reply() {
  jq -cn --argjson w "$1" --arg l "$2" --arg line "$3" \
    '{wrote: $w, label: (if $l == "" then null else $l end), line: (if $line == "" then null else $line end)}'
}
# last_err: the last line of stderr, without its `stop: `.
last_err() { local e; e="$(tail -1 "$errf")"; printf '%s' "${e#stop: }"; }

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
      rc=0; conv="$(python3 "$here/../github/issue_conventions.py" get "$1")" || rc=$?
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

if ! new="$(answer_label "$slug" "$answer" "$size" 2>"$errf")"; then
  reply false "" "not labeled $name: $(last_err)"; exit 0
fi
lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
[ "$(lower "$old")" != "$(lower "$new")" ] || old=""
if [ -z "$new$old" ]; then reply false "" ""; exit 0; fi

routed="$(jq -c --arg o "$old" '.labels.nodes |= ((. // []) | map(select((.name | ascii_downcase) != ($o | ascii_downcase))))' <<<"$issue" \
  | bash "$here/router.sh")" || exit 1
if [ "$(jq -r .stage <<<"$routed")" != unlabeled ]; then
  reply false "$new" "not labeled $name: its labels route it: $(jq -r .reason <<<"$routed")"; exit 0
fi

edit=()
[ -z "$new" ] || edit+=(--add "$new")
[ -z "$old" ] || edit+=(--remove "$old")
if ! edited="$(bash "$here/edit-labels.sh" "$slug" "$number" "${edit[@]}" 2>"$errf")"; then
  reply false "$new" "not labeled $name: $(last_err)"; exit 0
fi
made=""; [ "$edited" != made ] || made=" (made the label)"
if [ -z "$new" ]; then reply true "" "took $old off $name"
else reply true "$new" "labeled $name $new${old:+, took off $old}$made"; fi
