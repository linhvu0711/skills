#!/usr/bin/env bash
# answer-label.sh: the label writer. It writes the user's answer to a
# Proposal to the Label store (../github/label_store.py) as the label that
# fits, so no skill guesses the step again: it picks the label (answer_label
# below), asks the Router whether the issue's labels route it already, and
# when they do not, adds the label and takes off the old one the caller
# names, in one store write. Nothing goes to GitHub. run-in-t3's kickoff.sh
# and the orchestrator write an answer this way.
#
# Usage: answer-label.sh <owner/repo> <answer> [--size XS|S|M|L|XL|XXL] [--remove <label>] [--name <text>] < <issue json>
#
# <answer> is skip or a word of route_list in labels.sh, and --size goes
# with ship only. --remove is a label the caller owns and the answer
# replaces, such as the label of an earlier answer. --name is how the line
# names the issue, #<number> when not given.
#
# stdin: one issue as the Router reads it. The old label does not count
# when the Router reads it, since the write takes it off.
#
# Exit 0: one JSON line, {wrote, label, line}. wrote is true when the store
# write ran; label is the answer's label, or null when it has none; line is
# what the caller prints, or null when there is no label to add or take off:
#   labeled <name> <label>[, took off <old>]
#   took <old> off <name>
#   not labeled <name>: its labels route it: <the Router's reason>
#   not labeled <name>: <why>, when the store write failed
# Exit 1: jq or python3 is not installed, or the Router failed, its `stop:`
# on stderr.
# Exit 64: a wrong command line, or stdin that is not one issue, with the
# usage after the reason on stderr.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=labels.sh
. "$here/labels.sh"
. "$here/../die.sh"
usage="usage: answer-label.sh <owner/repo> <skip|$route_list> [--size $size_list] [--remove <label>] [--name <text>] < <issue json>"

command -v jq >/dev/null || die "jq is not installed"
command -v python3 >/dev/null || die "python3 is not installed"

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

# answer_label <answer> [<size>]: the label an answer to a proposal writes,
# so no skill guesses it again: bug for triage, seed for grill, manual for
# task, size/<size> for ship. Nothing for the rest.
answer_label() {
  case "$1" in
    triage) echo bug ;;
    grill) echo seed ;;
    task) echo manual ;;
    ship) echo "size/$2" ;;
  esac
}

new="$(answer_label "$answer" "$size")"
lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
[ "$(lower "$old")" != "$(lower "$new")" ] || old=""
if [ -z "$new$old" ]; then reply false "" ""; exit 0; fi

routed="$(jq -c --arg o "$old" '.labels |= ((. // []) | map(select(ascii_downcase != ($o | ascii_downcase))))' <<<"$issue" \
  | bash "$here/router.sh")" || exit 1
if [ "$(jq -r .stage <<<"$routed")" != unlabeled ]; then
  reply false "$new" "not labeled $name: its labels route it: $(jq -r .reason <<<"$routed")"; exit 0
fi

if [ -n "$new" ]; then
  write=(add "$slug" "$number" "$new")
  [ -z "$old" ] || write+=(--remove "$old")
else
  write=(remove "$slug" "$number" "$old")
fi
if ! python3 "$here/../github/label_store.py" "${write[@]}" >/dev/null 2>"$errf"; then
  reply false "$new" "not labeled $name: $(last_err)"; exit 0
fi
if [ -z "$new" ]; then reply true "" "took $old off $name"
else reply true "$new" "labeled $name $new${old:+, took off $old}"; fi
