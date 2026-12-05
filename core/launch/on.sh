# on.sh: what the word after `on` names, the base of a ticket's PR: an open
# PR or a branch. line.sh and run-in-t3's kickoff.sh share it. Source it; it
# defines one function and runs nothing.

# on_base <owner/repo> <value>: sets ON_PR to the PR number for `80`, `#80`, or
# `https://github.com/<owner/repo>/pull/80`, else ON_BRANCH to a value
# `git check-ref-format --branch` takes. Both start empty, so a caller under
# `set -u` reads both. Returns 1 for anything else, an empty value too.
on_base() {
  ON_PR=""; ON_BRANCH=""
  if [[ "$2" =~ ^#?([0-9]+)$ ]] || [[ "$2" =~ ^https://github\.com/$1/pull/([0-9]+)/?$ ]]; then
    ON_PR="${BASH_REMATCH[1]}"
  elif [ -n "$2" ] && git check-ref-format --branch "$2" >/dev/null 2>&1; then
    ON_BRANCH="$2"
  else
    return 1
  fi
}
