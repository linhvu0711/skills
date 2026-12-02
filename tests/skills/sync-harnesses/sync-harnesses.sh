# sync-harnesses.sh: the cases for sync-harnesses's sync-harnesses.sh.
# tests/run.sh sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

# fake_machine: a healthy fake machine in $T/machine, per fixtures/machine.sh. Sets T, and H, its
# home.
fake_machine() {
  T="$(cd "$(mktemp -d)" && pwd -P)"
  bash "$here/fixtures/machine.sh" "$T/machine"
  H="$T/machine/home"
}

# sync_machine: run the check on the fake machine.
sync_machine() { run "$T/machine/sync"; }

# json <file> <filter>: rewrite a JSON file through jq.
json() { jq "$2" "$1" > "$1.new"; mv "$1.new" "$1"; }

healthy='claude       skills 2/2 · subagents 1/1 · hooks 6/6 · rules 1/1
codex        skills 2/2 · subagents 1/1 · hooks 7/7 · rules 1/1
antigravity  skills 2/2 · hooks 6/6 · rules 2/2
devin in T3  on · swe-2-1-medium answers'

t_sync_remakes_skill_link() {
  # Given: Claude Code's link to the demo skill removed
  fake_machine
  rm "$H/.claude/skills/demo"
  # When
  sync_machine
  # Then
  eq exit 0 "$code"
  eq stdout "$healthy
fixed: linked ~/.claude/skills/demo" "$out"
}

t_sync_rewrites_subagent_file() {
  # Given: Codex's helper agent file removed
  fake_machine
  rm "$H/.codex/agents/helper.toml"
  # When
  sync_machine
  # Then
  eq exit 0 "$code"
  has fixed 'fixed: wrote ~/.codex/agents/helper.toml' "$out"
  has codex 'codex        skills 2/2 · subagents 1/1 · hooks 7/7 · rules 1/1' "$out"
}

t_sync_puts_back_subagent_gate() {
  # Given: Claude Code's settings with the subagent gate's entry taken out
  fake_machine
  json "$H/.claude/settings.json" '.hooks.PreToolUse |= map(select(any(.hooks[]?; .command | contains("/subagent-gate.sh")) | not))'
  # When
  sync_machine
  # Then
  eq exit 0 "$code"
  has fixed 'fixed: wrote ~/.claude/settings.json' "$out"
  has claude 'claude       skills 2/2 · subagents 1/1 · hooks 6/6 · rules 1/1' "$out"
}

t_sync_names_stale_tier_model() {
  # Given: T3's Antigravity list without the tier tables' Antigravity model
  fake_machine
  printf '{"models":[{"slug":"gemini-4-argon"}]}\n' > "$H/.t3/caches/antigravity.json"
  before="$(cat "$T/machine/repo/skills/demo/agents/helper.md")"
  # When
  sync_machine
  # Then
  eq exit 1 "$code"
  has problem 'problem: core/subagents/model-tiers.md: T3 Antigravity does not offer gemini-4-neon' "$out"
  eq agent "$before" "$(cat "$T/machine/repo/skills/demo/agents/helper.md")"
}

t_sync_devin_missing_from_t3() {
  # Given: T3 with no Devin entry at all
  fake_machine
  json "$H/.t3/userdata/settings.json" '.providerInstances |= del(.acpRegistry_devin)'
  # When
  sync_machine
  # Then
  eq exit 0 "$code"
  has devin 'devin in T3  off' "$out"
  has warn 'warn: Devin is off in T3, so these move to their next try: helper' "$out"
  [ ! -e "$T/machine/devin.calls" ] || eq devin.calls absent there
}

t_sync_names_agent_link_cannot_render() {
  # Given: a second agent with no tier line
  fake_machine
  sed -e 's/^name: helper$/name: helper2/' -e '/^tier: 2$/d' \
    "$T/machine/repo/skills/demo/agents/helper.md" > "$T/machine/repo/skills/demo/agents/helper2.md"
  # When
  sync_machine
  # Then
  eq exit 1 "$code"
  has claude 'claude       skills 2/2 · subagents 1/2 · hooks 6/6 · rules 1/1' "$out"
  has codex 'codex        skills 2/2 · subagents 1/2 · hooks 7/7 · rules 1/1' "$out"
  has antigravity 'antigravity  skills 2/2 · hooks 6/6 · rules 2/2' "$out"
  eq problems 'problem: skills/demo/agents/helper2.md:5: no tier line' "$(grep '^problem:' <<<"$out")"
}

t_sync_counts_hooks_of_healthy_machine() {
  # Given: a healthy machine, whose hook entries link.sh wrote alone
  fake_machine
  # When
  sync_machine
  # Then
  eq "exit and stdout" "0|$healthy" "$code|$out"
}

t_sync_names_unread_hook_file() {
  # Given: Codex's hooks file not JSON
  fake_machine
  printf 'not json\n' > "$H/.codex/hooks.json"
  # When
  sync_machine
  # Then
  eq exit 1 "$code"
  has codex 'codex        skills 2/2 · subagents 1/1 · hooks 0/7 · rules 1/1' "$out"
}

t_sync_names_own_rules_file() {
  # Given: a healthy machine, then a CLAUDE.md of the user's own
  fake_machine
  printf 'mine\n' > "$H/.claude/CLAUDE.md"
  # When
  sync_machine
  # Then
  eq "exit, claude line, problem" "1|claude       skills 2/2 · subagents 1/1 · hooks 6/6 · rules 0/1|problem: ~/.claude/CLAUDE.md is not this repo's CLAUDE.md" \
    "$code|$(grep '^claude ' <<<"$out")|$(grep '^problem: ~/.claude/CLAUDE.md' <<<"$out")"
}

cases=(
  "sync remakes a missing skill link|t_sync_remakes_skill_link"
  "sync rewrites a missing subagent file|t_sync_rewrites_subagent_file"
  "sync puts back the subagent gate|t_sync_puts_back_subagent_gate"
  "sync names a tier model T3 no longer offers|t_sync_names_stale_tier_model"
  "sync takes Devin missing from T3 as off|t_sync_devin_missing_from_t3"
  "sync names an agent link.sh cannot render once|t_sync_names_agent_link_cannot_render"
  "sync counts the hooks of a healthy machine|t_sync_counts_hooks_of_healthy_machine"
  "sync names a hook file it cannot read|t_sync_names_unread_hook_file"
  "sync names a rules file of the user's own|t_sync_names_own_rules_file"
)
