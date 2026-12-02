# session-rules.sh: the cases for hooks/session-rules.sh. tests/run.sh
# sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

t_session_rules_adds_repo_rules() {
  # Given: a repo with rules/shared.md and the hook
  repo; mkdir hooks; cp "$here/../../hooks/session-rules.sh" hooks/
  # When
  run bash hooks/session-rules.sh antigravity <<<'{}'
  # Then
  eq "system message" "$(printf "The user's rules for every chat on this Mac follow. Follow them.\n\nRule one.")" \
    "$(jq -r '.injectSteps[0].systemMessage.systemMessage' <<<"$out")"
}

cases=(
  "session rules hook adds the repo's shared rules|t_session_rules_adds_repo_rules"
)
