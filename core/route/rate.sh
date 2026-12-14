#!/usr/bin/env bash
# rate.sh: the rating writer. It writes a ticket's Difficulty: the label
# difficulty/<level> to the Label store (../github/label_store.py), then a
# comment on the issue with the Difficulty lines of
# ../github/issue-rules.md § Difficulty. The orchestrator's `rated`, a yes to
# a ship Proposal, and run-in-t3's kickoff.sh rate a ticket this way.
#
# Usage: rate.sh <owner/repo> --unknowns low|high <why> --stakes low|high <why> [--name <text>] < <issue json>
#
# The level is difficulty_level in labels.sh. --name is how a line names the
# issue, #<number> when not given.
#
# stdin: one issue as the Router reads it. One that has a difficulty label
# already is rated: nothing is written, and the level is its label's.
#
# Exit 0: one JSON line, {level, lines}. lines is what the caller prints:
#   labeled <name> difficulty/<level>
#   not labeled <name>: <why>, when the store write failed; the comment
#     still posts
#   not commented <name>: <why>, when the comment failed
# Exit 1: jq, gh, or python3 is not installed, `stop:` on stderr.
# Exit 64: a wrong command line, or stdin that is not one issue, with the
# usage after the reason on stderr.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=labels.sh
. "$here/labels.sh"
. "$here/../github/gh.sh"
. "$here/../die.sh"
usage="usage: rate.sh <owner/repo> --unknowns low|high <why> --stakes low|high <why> [--name <text>] < <issue json>"

command -v jq >/dev/null || die "jq is not installed"
command -v gh >/dev/null || die "gh is not installed"
command -v python3 >/dev/null || die "python3 is not installed"

[ $# -ge 1 ] || die_usage "$usage"
slug="$1"; shift
[[ "$slug" =~ ^[^/[:space:]]+/[^/[:space:]]+$ ]] || die_usage "$usage" "first argument must be <owner/repo>, got: $slug"
unknowns=""; unknowns_why=""; stakes=""; stakes_why=""; name=""
while [ $# -gt 0 ]; do
  case "$1" in
    --unknowns|--stakes)
      one_of 'low|high' "${2:-}" || die_usage "$usage" "$1 must be low or high, got: ${2:-nothing}"
      [ -n "${3:-}" ] || die_usage "$usage" "$1 needs a why after its answer"
      if [ "$1" = --unknowns ]; then unknowns="$2"; unknowns_why="$3"; else stakes="$2"; stakes_why="$3"; fi
      shift 3 ;;
    --name) [ -n "${2:-}" ] || die_usage "$usage" "--name needs text"; name="$2"; shift 2 ;;
    *) die_usage "$usage" "unexpected argument: $1" ;;
  esac
done
[ -n "$unknowns" ] && [ -n "$stakes" ] || die_usage "$usage" "name both --unknowns and --stakes"

issue="$(cat)"
jq -e 'type == "object" and has("number") and has("state")' <<<"$issue" >/dev/null 2>&1 \
  || die_usage "$usage" "stdin must be one issue as JSON"
number="$(jq -r .number <<<"$issue")"
[ -n "$name" ] || name="#$number"

errf="$(mktemp)"; trap 'rm -f "$errf"' EXIT

# reply <level> <line>...: the one JSON line.
reply() {
  local level="$1"; shift
  jq -cn --arg l "$level" '{level: $l, lines: $ARGS.positional}' --args ${@+"$@"}
}
# last_err: the last line of stderr, without its `stop: `.
last_err() { local e; e="$(tail -1 "$errf")"; printf '%s' "${e#stop: }"; }

rated="$(difficulty_of "$issue")"
if [ -n "$rated" ]; then reply "$rated"; exit 0; fi

level="$(difficulty_level "$unknowns" "$stakes")"
label="difficulty/$level"
lines=()
if python3 "$here/../github/label_store.py" add "$slug" "$number" "$label" >/dev/null 2>"$errf"; then
  lines+=("labeled $name $label")
else
  lines+=("not labeled $name: $(last_err)")
fi
body="$(printf -- '- Difficulty: %s\n  - Unknowns: %s. %s\n  - Stakes: %s. %s' "$level" "$unknowns" "$unknowns_why" "$stakes" "$stakes_why")"
gh_out issue comment "$number" --repo "$slug" --body "$body" || lines+=("not commented $name: $err")
reply "$level" "${lines[@]}"
