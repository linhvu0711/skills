# link.sh: the cases for scripts/link.sh and the post-commit, post-checkout,
# post-merge, and post-rewrite hooks that run it. tests/run.sh sources this
# file after lib.sh and runs its cases.

# linked [<skill>...]: repo with skills/<skill>/SKILL.md for each, and empty
# local skills folders at $T/agents, $T/claude, and $T/gskills (Antigravity),
# and one T3 Antigravity folder, $T/t3/p1.
linked() {
  repo; local n
  for n in "$@"; do mkdir -p "skills/$n"; printf -- '---\nname: %s\n---\n' "$n" > "skills/$n/SKILL.md"; done
  mkdir -p "$T/agents" "$T/claude" "$T/cagents" "$T/codex" "$T/gskills" "$T/t3/p1"
}

link_sh() { run env SKILLS_HOME="$T/agents" CLAUDE_SKILLS_HOME="$T/claude" CLAUDE_AGENTS_HOME="$T/cagents" CODEX_AGENTS_HOME="$T/codex" \
  ANTIGRAVITY_SKILLS_HOME="$T/gskills" ANTIGRAVITY_PLUGINS_HOME="$T/gplugins" T3_ANTIGRAVITY_HOME="$T/t3" \
  CLAUDE_SETTINGS_FILE="$T/claude-settings.json" CODEX_HOOKS_FILE="$T/codex-hooks.json" \
  CLAUDE_RULES_FILE="$T/CLAUDE.md" CODEX_RULES_FILE="${codex_rules:-$T/AGENTS.md}" ANTIGRAVITY_RULES_FILE="$T/GEMINI.md" \
  bash "${1:-scripts/link.sh}" "${@:2}"; }

# with_gate: this checkout's hooks/ in the repo, so link.sh wires its hooks.
with_gate() { cp -R "$scripts_dir/../hooks" hooks; }

# hook <name> <line>...: hooks/<name>.sh with one `# hook: <line>` per line.
hook() {
  local n="$1" l; shift; mkdir -p hooks
  { printf '#!/usr/bin/env bash\n'; for l in "$@"; do printf '# hook: %s\n' "$l"; done; } > "hooks/$n.sh"
}

t_link_links_new_skill() {
  linked demo; link_sh
  eq exit 0 "$code"
  eq stdout "$(printf 'linked %s\nlinked %s\nlinked %s\nlinked %s\nwrote %s\nwrote %s\nwrote %s' "$T/agents/demo" "$T/claude/demo" "$T/gskills/demo" "$T/t3/p1/config/plugins" \
    "$T/CLAUDE.md" "$T/AGENTS.md" "$T/GEMINI.md")" "$out"
  eq "agents link" "$R/skills/demo" "$(readlink "$T/agents/demo")"
  eq "claude link" "$T/agents/demo" "$(readlink "$T/claude/demo")"
  eq "antigravity link" "$T/agents/demo" "$(readlink "$T/gskills/demo")"
  link_sh
  eq "second run" "" "$out$err"
}

t_link_follows_rename() {
  linked old; link_sh
  rm "$T/claude/old"; ln -s ../../.agents/skills/old "$T/claude/old"
  mv skills/old skills/new; link_sh
  eq exit 0 "$code"
  has stdout "unlinked $T/agents/old" "$out"
  has stdout "unlinked $T/claude/old" "$out"
  has stdout "linked $T/claude/new" "$out"
  has stdout "unlinked $T/gskills/old" "$out"
  has stdout "linked $T/gskills/new" "$out"
  eq "ls agents" new "$(ls "$T/agents")"
  eq "ls claude" new "$(ls "$T/claude")"
  eq "ls gskills" new "$(ls "$T/gskills")"
}

t_link_leaves_other_names() {
  linked demo gone; mkdir "$T/agents/demo"; ln -s "$T/elsewhere/gone" "$T/agents/gone"
  link_sh
  eq exit 0 "$code"
  has stderr "skip: $T/agents/demo is not this repo's demo" "$err"
  has stderr "skip: $T/agents/gone is a link to nothing, not made here" "$err"
  [ -d "$T/agents/demo" ] && [ ! -L "$T/agents/demo" ] || eq "agents/demo" "a folder" "changed"
  eq "gone link" "$T/elsewhere/gone" "$(readlink "$T/agents/gone")"
  eq "ls claude" "" "$(ls "$T/claude")"
}

t_link_skips_worktree() {
  linked demo; git add skills; git commit -qm skill
  git worktree add -q "$T/wt" -b wt; cd "$T/wt"; link_sh
  eq exit 0 "$code"
  eq output "" "$out$err"
  eq "ls agents" "" "$(ls "$T/agents")"
}

t_link_writes_last_try() {
  # Given: a tier-3 checker
  linked demo; agent demo helper
  sed -i.bak -e 's/^tier: 1$/tier: 3/' -e 's/^checker: no$/checker: yes/' skills/demo/agents/helper.md
  # When
  link_sh
  # Then
  eq exit 0 "$code"
  has "claude model" "model: claude-opus-5-5
effort: high" "$(cat "$T/cagents/helper.md")"
  has "codex model" 'model = "gpt-6.2-sol"
model_reasoning_effort = "medium"' "$(cat "$T/codex/helper.toml")"
}

t_link_writes_claude_form() {
  # Given: a skill with one agent file and a Codex openai.yaml
  linked demo; agent demo helper; printf 'interface: {}\n' > skills/demo/agents/openai.yaml
  # When
  link_sh
  # Then
  eq exit 0 "$code"
  has stdout "wrote $T/cagents/helper.md" "$out"
  [ ! -L "$T/cagents/helper.md" ] || eq "cagents/helper.md" "a file" "a link"
  eq "claude form" "$(printf '%s\n' '---' \
    '# Made by scripts/link.sh from skills/demo/agents/helper.md. Edit that file, not this one.' \
    'name: helper' 'description: Reviews one "demo" diff.' 'tools: Read, Grep, Glob, Bash' \
    'model: claude-haiku-5-5' 'effort: high' '---' 'Review the diff.' 'Match \d+ in "x".')" \
    "$(cat "$T/cagents/helper.md")"
  eq "ls cagents" helper.md "$(ls "$T/cagents")"
  link_sh
  eq "second run" "" "$out$err"
}

t_link_writes_codex_form() {
  # Given: a skill with one agent file
  linked demo; agent demo helper
  # When
  link_sh
  # Then
  eq exit 0 "$code"
  has stdout "wrote $T/codex/helper.toml" "$out"
  eq "codex form" "$(printf '%s\n' \
    '# Made by scripts/link.sh from skills/demo/agents/helper.md. Edit that file, not this one.' \
    'name = "helper"' 'description = "Reviews one \"demo\" diff."' 'model = "gpt-6.1-terra"' \
    'model_reasoning_effort = "low"' 'developer_instructions = """' 'Review the diff.' \
    'Match \\d+ in "x".' '"""')" "$(cat "$T/codex/helper.toml")"
  link_sh
  eq "second run" "" "$out$err"
}

t_link_leaves_other_codex_agent() {
  # Given: a Codex agent file of the user's own holds the agent's name
  linked demo; agent demo helper; printf 'name = "mine"\n' > "$T/codex/helper.toml"
  # When
  link_sh
  # Then
  eq exit 0 "$code"
  has stderr "skip: $T/codex/helper.toml is not this repo's helper.toml" "$err"
  eq "own file" 'name = "mine"' "$(cat "$T/codex/helper.toml")"
}

t_link_keeps_agent_on_tier_model_none() {
  # Given: an agent linked, then its tier-1 Claude model set to none
  linked demo; agent demo helper; link_sh
  awk -F '\t' -v OFS='\t' 'NR == 41 { $2 = "none" } { print }' core/subagents/model-tiers.md > core/subagents/model-tiers.md.new; mv core/subagents/model-tiers.md.new core/subagents/model-tiers.md
  # When
  link_sh
  # Then
  eq exit 0 "$code"
  has stderr "skip: skills/demo/agents/helper.md:5: tier 1 for claude: none is no model it can run" "$err"
  has "cagents/helper.md" "model: claude-haiku-5-5" "$(cat "$T/cagents/helper.md")"
}

t_link_writes_codex_form_when_claude_try_fails() {
  # Given: an agent whose tier-1 Claude model is none and whose Codex model is good
  linked demo; agent demo helper
  awk -F '\t' -v OFS='\t' 'NR == 41 { $2 = "none" } { print }' core/subagents/model-tiers.md > core/subagents/model-tiers.md.new; mv core/subagents/model-tiers.md.new core/subagents/model-tiers.md
  # When
  link_sh
  # Then
  eq exit 0 "$code"
  has "codex/helper.toml" 'model = "gpt-6.1-terra"' "$(cat "$T/codex/helper.toml")"
  [ ! -e "$T/cagents/helper.md" ] || eq "cagents/helper.md" "none" "written"
}

t_link_status_names_codex_form_it_cannot_render() {
  # Given: everything linked, then the tier-1 Codex model set to none
  linked demo; agent demo helper; with_gate; link_sh
  awk -F '\t' -v OFS='\t' 'NR == 41 { $3 = "none" } { print }' core/subagents/model-tiers.md > core/subagents/model-tiers.md.new; mv core/subagents/model-tiers.md.new core/subagents/model-tiers.md
  # When
  link_sh scripts/link.sh --status
  # Then
  eq "agent lines" "$(printf 'ok\tagent\tclaude\thelper\t%s\t%s\n' "$T/cagents/helper.md" "$T/cagents"
    printf 'stale\tagent\tcodex\thelper\t%s\t%s\t%s\n' "$T/codex/helper.toml" "$T/codex" "skills/demo/agents/helper.md:5: tier 1 for codex: none is no model it can run")" \
    "$(awk -F '\t' '$2 == "agent"' <<<"$out")"
}

t_link_removes_renamed_agent_forms() {
  # Given: an agent written once into every harness
  linked demo; agent demo helper; link_sh
  # When: it is renamed
  sed 's/^name: helper$/name: aide/' skills/demo/agents/helper.md > skills/demo/agents/aide.md
  rm skills/demo/agents/helper.md; link_sh
  # Then
  eq exit 0 "$code"
  has stdout "removed $T/cagents/helper.md" "$out"
  has stdout "removed $T/codex/helper.toml" "$out"
  eq "ls cagents" aide.md "$(ls "$T/cagents")"
  eq "ls codex" aide.toml "$(ls "$T/codex")"
}

t_link_writes_shared_agent_forms() {
  # Given: the shared explorer file
  linked demo; with_tiers; mkdir -p agents
  printf -- '---\n%s\n---\nFind the fact.\n' "${full_agent/name: helper/name: explorer}" > agents/explorer.md
  # When
  link_sh
  # Then
  eq exit 0 "$code"
  has stdout "wrote $T/cagents/explorer.md" "$out"
  has stdout "wrote $T/codex/explorer.toml" "$out"
  eq "mark" "# Made by scripts/link.sh from agents/explorer.md. Edit that file, not this one." \
    "$(sed -n 2p "$T/cagents/explorer.md")"
  link_sh
  eq "second run" "" "$out$err"
}

t_link_leaves_other_agent() {
  # Given: a file of the user's own holds the agent's name
  linked demo; agent demo helper; printf 'mine\n' > "$T/cagents/helper.md"
  # When
  link_sh
  # Then
  eq exit 0 "$code"
  has stderr "skip: $T/cagents/helper.md is not this repo's helper.md" "$err"
  eq "own file" mine "$(cat "$T/cagents/helper.md")"
}

t_link_writes_claude_rules() {
  # Given: shared rules and Claude Code's own rules
  linked demo; printf 'Claude rule.\n' > rules/claude.md
  # When
  link_sh
  # Then
  eq "CLAUDE.md" "$(printf '# Made by scripts/link.sh from rules. Edit that file, not this one.\n\n@%s\n@%s' "$R/rules/shared.md" "$R/rules/claude.md")" "$(cat "$T/CLAUDE.md")"
}

t_link_writes_codex_rules() {
  # Given: shared rules and Codex's own rules
  linked demo; printf 'Codex rule.\n' > rules/codex.md
  # When
  link_sh; link_sh
  # Then
  eq "AGENTS.md and second run" "$(printf '# Made by scripts/link.sh from rules. Edit that file, not this one.\n\nRule one.\n\nCodex rule.')|" "$(cat "$T/AGENTS.md")|$out$err"
}

t_link_writes_antigravity_rules() {
  # Given: shared rules alone
  linked demo
  # When
  link_sh
  # Then
  eq "GEMINI.md" "$(printf '# Made by scripts/link.sh from rules. Edit that file, not this one.\n\n@[shared rules](%s)' "$R/rules/shared.md")" "$(cat "$T/GEMINI.md")"
}

t_link_leaves_own_rules_file() {
  # Given: a CLAUDE.md of the user's own
  linked demo; printf 'mine\n' > "$T/CLAUDE.md"
  # When
  link_sh
  # Then
  eq "exit, skip, file" "0|skip: $T/CLAUDE.md is not this repo's CLAUDE.md|mine" \
    "$code|$(grep '^skip: .*CLAUDE' <<<"$err")|$(cat "$T/CLAUDE.md")"
}

t_link_leaves_rules_file_it_cannot_write() {
  # Given: a marked Codex copy with old text, in a folder no one may write
  linked demo; mkdir "$T/ro"
  printf '# Made by scripts/link.sh from rules. Edit that file, not this one.\nold\n' > "$T/ro/AGENTS.md"; codex_rules="$T/ro/AGENTS.md"; chmod 555 "$T/ro"
  # When
  link_sh
  # Then
  chmod 755 "$T/ro"
  eq "exit, skip, file" "0|skip: cannot write $T/ro/AGENTS.md|old" \
    "$code|$(grep '^skip: cannot' <<<"$err")|$(sed -n 2p "$T/ro/AGENTS.md")"
}

t_link_status_names_each_rules_file() {
  # Given: the rules files written, then the shared rules changed and GEMINI.md gone
  linked demo; link_sh
  printf 'Rule two.\n' >> rules/shared.md; rm "$T/GEMINI.md"
  # When
  link_sh scripts/link.sh --status
  # Then
  eq "rules lines" "$(status_lines "ok rules claude CLAUDE.md $T/CLAUDE.md $T" "stale rules codex AGENTS.md $T/AGENTS.md $T" \
    "missing rules antigravity GEMINI.md $T/GEMINI.md $T")" "$(grep "$(printf '\trules\t')" <<<"$out")"
}

t_link_writes_claude_entry_per_hook_line() {
  # Given: a hook with two claude lines, and a settings file with a key and a
  # hook of the user's own
  linked demo; hook demo 'claude PreToolUse Bash timeout=10' 'claude Stop'
  printf '%s' '{"model":"opus","hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"mine.sh"}]}]}}' > "$T/claude-settings.json"
  # When
  link_sh
  # Then
  eq settings '{"model":"opus","hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"mine.sh"}]},{"matcher":"Bash","hooks":[{"type":"command","command":"bash '"'$R/hooks/demo.sh'"' claude","timeout":10}]}],"Stop":[{"hooks":[{"type":"command","command":"bash '"'$R/hooks/demo.sh'"' claude","timeout":5}]}]}}' \
    "$(jq -c . "$T/claude-settings.json")"
}

t_link_writes_codex_hook_entries_once() {
  # Given: a hook with a codex line, and no codex hooks file
  linked demo; hook demo 'codex UserPromptSubmit'
  # When
  link_sh; link_sh
  # Then
  eq "hooks and second run" '{"hooks":{"UserPromptSubmit":[{"hooks":[{"type":"command","command":"bash '"'$R/hooks/demo.sh'"' codex","timeout":5}]}]}}|' \
    "$(jq -c . "$T/codex-hooks.json")|$out$err"
}

t_link_replaces_old_path_in_place() {
  # Given: the hook's entry from an old path, before a group of the user's own
  linked demo; hook demo 'claude PreToolUse Bash'
  printf '%s' '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"bash '"'/old/.agents/hooks/demo.sh'"' claude","timeout":10}]},{"matcher":"Bash","hooks":[{"type":"command","command":"mine.sh"}]}]}}' > "$T/claude-settings.json"
  # When
  link_sh
  # Then
  eq settings '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"bash '"'$R/hooks/demo.sh'"' claude","timeout":5}]},{"matcher":"Bash","hooks":[{"type":"command","command":"mine.sh"}]}]}}' \
    "$(jq -c . "$T/claude-settings.json")"
}

t_link_removes_unasked_owned_entry() {
  # Given: a gone hook's command beside one of the user's own, and an old
  # claude entry of a hook that has no claude line
  linked demo; hook demo 'codex Stop'
  printf '%s' '{"hooks":{"PreToolUse":[{"matcher":"Agent","hooks":[{"type":"command","command":"bash '"'$R/hooks/gone.sh'"' claude"},{"type":"command","command":"audit.sh"}]}],"Stop":[{"hooks":[{"type":"command","command":"bash '"'/old/hooks/demo.sh'"' claude"}]}]}}' > "$T/claude-settings.json"
  # When
  link_sh
  # Then
  eq settings '{"hooks":{"PreToolUse":[{"matcher":"Agent","hooks":[{"type":"command","command":"audit.sh"}]}]}}' \
    "$(jq -c . "$T/claude-settings.json")"
}

t_link_leaves_settings_not_json() {
  # Given: a hook with a claude line, and settings that are not JSON
  linked demo; hook demo 'claude Stop'
  printf 'not json\n' > "$T/claude-settings.json"
  # When
  link_sh
  # Then
  eq "exit, skip, file" "0|skip: $T/claude-settings.json is not JSON|not json" \
    "$code|$(grep '^skip: .*JSON' <<<"$err")|$(cat "$T/claude-settings.json")"
}

t_link_claude_prompt_entry_prints_reminder() {
  # Given: this checkout's hooks, linked
  linked demo; with_gate; link_sh
  local cmd; cmd="$(jq -r '.hooks.UserPromptSubmit[].hooks[].command | select(contains("/plain-style.sh"))' "$T/claude-settings.json")"
  # When
  run bash -c "$cmd" <<<'{"prompt":"hi"}'
  # Then
  eq "stdout line 1" "Reminder from the user's rules (\`rules/shared.md\` in the skills repo) for your reply to them:" "$(printf '%s\n' "$out" | sed -n 1p)"
}

t_link_leaves_hook_file_it_cannot_write() {
  # Given: the codex hooks file is a link into a folder no one may write
  linked demo; hook demo 'codex Stop'
  mkdir "$T/ro"; printf '{}' > "$T/ro/hooks.json"; ln -s "$T/ro/hooks.json" "$T/codex-hooks.json"; chmod 555 "$T/ro"
  # When
  link_sh
  # Then
  chmod 755 "$T/ro"
  eq "exit, skip, file" "0|skip: cannot write $T/ro/hooks.json|{}" \
    "$code|$(grep '^skip: cannot' <<<"$err")|$(cat "$T/ro/hooks.json")"
}

t_link_writes_through_linked_hook_file() {
  # Given: the settings path is a link to a file in a dotfiles folder
  linked demo; hook demo 'claude PreToolUse Bash'; mkdir -p "$T/dot"
  printf '%s' '{"model":"opus"}' > "$T/dot/settings.json"; ln -s "$T/dot/settings.json" "$T/claude-settings.json"
  # When
  link_sh
  # Then
  eq exit 0 "$code"
  eq link "$T/dot/settings.json" "$(readlink "$T/claude-settings.json")"
  eq model opus "$(jq -r .model "$T/dot/settings.json")"
  eq "gate in target" 1 "$(jq '.hooks.PreToolUse | length' "$T/dot/settings.json")"
}

t_link_writes_antigravity_plugin_once() {
  # Given: a hook with two antigravity lines
  linked demo; hook demo 'antigravity PreToolUse run_command timeout=10' 'antigravity Stop'
  # When
  link_sh; link_sh
  # Then
  eq "hooks and second run" '{"skills-hooks":{"PreToolUse":[{"matcher":"run_command","hooks":[{"command":"./run-hook.sh demo","timeout":10}]}],"Stop":[{"command":"./run-hook.sh demo","timeout":5}]}}|' \
    "$(jq -c . "$T/gplugins/skills-hooks/hooks.json")|$out$err"
}

t_link_antigravity_handoff_runs_hook() {
  # Given: a hook that prints its harness argument, linked
  linked demo; hook demo 'antigravity Stop'; printf '%s\n' 'printf "%s\n" "$1"' >> hooks/demo.sh; link_sh
  # When
  run bash -c 'cd "$1" && ./run-hook.sh demo' _ "$T/gplugins/skills-hooks" <<<'{}'
  # Then
  eq stdout antigravity "$out"
}

t_link_leaves_unmarked_antigravity_plugin() {
  # Given: a skills-hooks plugin of the user's own
  linked demo; hook demo 'antigravity Stop'
  mkdir -p "$T/gplugins/skills-hooks"; printf '%s' '{"name":"skills-hooks"}' > "$T/gplugins/skills-hooks/plugin.json"
  # When
  link_sh
  # Then
  eq "skip, files, plugin.json" "skip: $T/gplugins/skills-hooks is not this repo's skills-hooks plugin|plugin.json|{\"name\":\"skills-hooks\"}" \
    "$(grep '^skip: .*skills-hooks' <<<"$err")|$(ls -A "$T/gplugins/skills-hooks")|$(cat "$T/gplugins/skills-hooks/plugin.json")"
}

t_link_removes_unasked_antigravity_plugin() {
  # Given: the plugin written, then the hook's only line moved to claude
  linked demo; hook demo 'antigravity Stop'; link_sh; hook demo 'claude Stop'
  # When
  link_sh
  # Then
  eq "plugin gone, removed line" "gone|removed $T/gplugins/skills-hooks" \
    "$([ -e "$T/gplugins/skills-hooks" ] && echo there || echo gone)|$(grep '^removed .*skills-hooks' <<<"$out")"
}

# old_plugin: the "skills" Antigravity plugin an earlier link.sh wrote, with
# helper's agent file, the plugin.json, and the gate's hooks.json.
old_plugin() {
  mkdir -p "$T/gplugins/skills/agents"
  printf -- '---\n# Made by scripts/link.sh from skills/demo/agents/helper.md. Edit that file, not this one.\nname: helper\n---\n' \
    > "$T/gplugins/skills/agents/helper.md"
  printf '%s\n' '{' '  "name": "skills",' \
    '  "description": "The skill agents of the skills repo, written by its scripts/link.sh."' '}' > "$T/gplugins/skills/plugin.json"
  printf '%s' '{"subagent-gate":{"PreToolUse":[]}}' > "$T/gplugins/skills/hooks.json"
}

t_link_writes_no_antigravity_plugin() {
  # Given: a skill with one agent file, and a hook with no antigravity line
  linked demo; agent demo helper; hook demo 'claude Stop'
  # When
  link_sh
  # Then
  eq plugins "" "$(ls -A "$T/gplugins")"
}

# no_jq: $T/nojq, a bin folder with every command on PATH but jq.
no_jq() {
  local d f n dirs; mkdir -p "$T/nojq"; IFS=: read -ra dirs <<<"$PATH"
  for d in "${dirs[@]}"; do
    for f in "$d"/*; do
      n="$(basename "$f")"
      [ -x "$f" ] && [ "$n" != jq ] && [ ! -e "$T/nojq/$n" ] || continue
      ln -s "$f" "$T/nojq/$n"
    done
  done
}

t_link_stops_without_jq() {
  # Given: the old skills plugin, and no jq on PATH
  linked demo; agent demo helper; with_gate; old_plugin; no_jq
  # When
  PATH="$T/nojq" link_sh
  # Then
  eq exit 1 "$code"
  has stderr jq "$err"
  eq files "$T/gplugins/skills/agents/helper.md
$T/gplugins/skills/hooks.json
$T/gplugins/skills/plugin.json" "$(find "$T/gplugins/skills" -type f | sort)"
}

t_link_links_plugins_into_each_t3() {
  # Given: two T3 Antigravity folders and no plugins folder yet
  linked demo; mkdir -p "$T/t3/p2/config"
  # When
  link_sh
  # Then
  eq exit 0 "$code"
  eq "p1 plugins" "$T/gplugins" "$(readlink "$T/t3/p1/config/plugins")"
  eq "p2 plugins" "$T/gplugins" "$(readlink "$T/t3/p2/config/plugins")"
  [ -d "$T/gplugins" ] || eq "gplugins" "a folder" "missing"
  link_sh
  eq "second run" "" "$out$err"
}

# status_lines <line>...: the lines, each with its spaces read as tabs.
status_lines() { printf '%s\n' "$@" | tr ' ' '\t'; }

t_link_status_names_every_target_ok() {
  # Given: a skill, an agent, and a hook, all linked
  linked demo; agent demo helper; hook demo 'claude PreToolUse Bash' 'codex Stop' 'antigravity Stop'; link_sh
  # When
  link_sh scripts/link.sh --status
  # Then
  eq exit 0 "$code"
  eq stderr "" "$err"
  eq stdout "$(status_lines "ok skill shared demo $T/agents/demo $T/agents" "ok skill claude demo $T/claude/demo $T/claude" \
    "ok skill antigravity demo $T/gskills/demo $T/gskills" "ok agent claude helper $T/cagents/helper.md $T/cagents" \
    "ok agent codex helper $T/codex/helper.toml $T/codex" "ok hook claude demo $T/claude-settings.json $T" \
    "ok hook codex demo $T/codex-hooks.json $T" "ok hook antigravity demo $T/gplugins/skills-hooks/hooks.json $T/gplugins" "ok plugins antigravity plugins $T/t3/p1/config/plugins $T/t3/p1" \
    "ok rules claude CLAUDE.md $T/CLAUDE.md $T" "ok rules codex AGENTS.md $T/AGENTS.md $T" "ok rules antigravity GEMINI.md $T/GEMINI.md $T")" "$out"
}

t_link_status_names_missing_and_held() {
  # Given: everything linked, then Claude Code's skill link gone, a Codex
  # agent file of the user's own, and Claude Code settings that are not JSON
  linked demo; agent demo helper; hook demo 'claude PreToolUse Bash' 'codex Stop'; link_sh
  rm "$T/claude/demo"; printf 'mine\n' > "$T/codex/helper.toml"; printf 'not json\n' > "$T/claude-settings.json"
  # When
  link_sh scripts/link.sh --status
  # Then
  eq "lines 2, 5, 6" "$(printf 'missing\tskill\tclaude\tdemo\t%s\t%s\n' "$T/claude/demo" "$T/claude"
    printf 'stale\tagent\tcodex\thelper\t%s\t%s\t%s\n' "$T/codex/helper.toml" "$T/codex" "$T/codex/helper.toml is not this repo's helper.toml"
    printf 'stale\thook\tclaude\tdemo\t%s\t%s\t%s\n' "$T/claude-settings.json" "$T" "$T/claude-settings.json is not JSON")" \
    "$(sed -n '2p;5p;6p' <<<"$out")"
}

t_link_status_names_agent_it_cannot_render() {
  # Given: everything linked, then a second agent with no tier line
  linked demo; agent demo helper; with_gate; link_sh
  agent demo helper2; grep -v '^tier: 1$' skills/demo/agents/helper2.md > skills/demo/agents/helper2.md.new; mv skills/demo/agents/helper2.md.new skills/demo/agents/helper2.md
  # When
  link_sh scripts/link.sh --status
  # Then
  eq "helper2 lines" "$(for l in "claude $T/cagents/helper2.md $T/cagents" "codex $T/codex/helper2.toml $T/codex"; do
      read -r h p f <<<"$l"; printf 'missing\tagent\t%s\thelper2\t%s\t%s\tskills/demo/agents/helper2.md:6: no tier line\n' "$h" "$p" "$f"; done)" \
    "$(grep helper2 <<<"$out")"
}

t_link_status_names_held_link_under_held_shared() {
  # Given: everything linked, then folders of the user's own in place of the
  # shared skill link and of Claude Code's
  linked demo; link_sh
  rm "$T/agents/demo" "$T/claude/demo"; mkdir "$T/agents/demo" "$T/claude/demo"
  # When
  link_sh scripts/link.sh --status
  # Then
  eq claude "$(printf 'stale\tskill\tclaude\tdemo\t%s\t%s\t%s' "$T/claude/demo" "$T/claude" "$T/claude/demo is not this repo's demo")" \
    "$(awk -F '\t' '$2 == "skill" && $3 == "claude"' <<<"$out")"
}

t_link_status_names_no_holder_for_own_dangling_link() {
  # Given: everything linked, then the shared skill link pointed at a folder
  # that is gone
  linked demo; link_sh
  rm "$T/agents/demo"; ln -s "$T/gone/skills/demo" "$T/agents/demo"
  # When
  link_sh scripts/link.sh --status
  # Then
  eq "skill lines" "$(printf 'stale\tskill\tshared\tdemo\t%s\t%s\t%s\n' "$T/agents/demo" "$T/agents" "$T/agents/demo is a link to nothing, not made here"
    status_lines "stale skill claude demo $T/claude/demo $T/claude" "stale skill antigravity demo $T/gskills/demo $T/gskills")" \
    "$(awk -F '\t' '$2 == "skill"' <<<"$out")"
}

t_link_status_names_no_holder_for_relative_dangling_link() {
  # Given: everything linked, then Claude Code's skill link in the relative
  # form, pointing to nothing
  linked demo; link_sh
  rm "$T/claude/demo"; ln -s ../../.agents/skills/demo "$T/claude/demo"
  # When
  link_sh scripts/link.sh --status
  # Then
  eq claude "$(status_lines "stale skill claude demo $T/claude/demo $T/claude")" \
    "$(awk -F '\t' '$2 == "skill" && $3 == "claude"' <<<"$out")"
}

t_link_status_names_no_holder_for_dangling_t3_plugins_link() {
  # Given: everything linked, then the plugins folder gone
  linked demo; link_sh
  rm -rf "$T/gplugins"
  # When
  link_sh scripts/link.sh --status
  # Then
  eq plugins "$(status_lines "stale plugins antigravity plugins $T/t3/p1/config/plugins $T/t3/p1")" \
    "$(awk -F '\t' '$2 == "plugins"' <<<"$out")"
}

t_link_status_names_missing_hook_entry() {
  # Given: a hook with a claude line, and no settings file
  linked demo; hook demo 'claude Stop'
  # When
  link_sh scripts/link.sh --status
  # Then
  has stdout "$(printf 'missing\thook\tclaude\tdemo\t%s\t%s' "$T/claude-settings.json" "$T")" "$out"
}

t_link_status_writes_nothing() {
  # Given: everything linked, then Claude Code's skill link gone
  linked demo; agent demo helper; with_gate; link_sh
  rm "$T/claude/demo"
  # When
  link_sh scripts/link.sh --status
  # Then
  [ ! -e "$T/claude/demo" ] && [ ! -L "$T/claude/demo" ] || eq "claude/demo" "absent" "present"
}

t_hooks_link_committed_skill() {
  linked; git config core.hooksPath scripts/git-hooks; export SKILLS_HOME="$T/agents" CLAUDE_SKILLS_HOME="$T/claude" CLAUDE_AGENTS_HOME="$T/cagents" ANTIGRAVITY_SKILLS_HOME="$T/gskills" \
    ANTIGRAVITY_PLUGINS_HOME="$T/gplugins" T3_ANTIGRAVITY_HOME="$T/t3"
  local main; main="$(git branch --show-current)"
  mkdir -p skills/demo; printf -- '---\nname: demo\ndescription: d\n---\n' > skills/demo/SKILL.md
  printf '# demo\n## Use it when\n## What you get\n## Needs\n## Fits with\n' > skills/demo/README.md
  git add skills; git commit -qm demo
  eq "after commit" "$R/skills/demo" "$(readlink "$T/agents/demo")"
  git checkout -q -b side HEAD~1
  eq "after checkout" "" "$(ls "$T/agents")"
  git merge -q "$main"
  eq "after merge" "$T/agents/demo" "$(readlink "$T/claude/demo")"
}

cases=(
  "link links a new skill into every folder|t_link_links_new_skill"
  "link follows a renamed skill|t_link_follows_rename"
  "link leaves a name something else holds|t_link_leaves_other_names"
  "link does nothing in a worktree|t_link_skips_worktree"
  "link writes a skill agent's Claude Code form|t_link_writes_claude_form"
  "link keeps an agent whose tier model is none|t_link_keeps_agent_on_tier_model_none"
  "link writes the Codex form when the Claude try fails|t_link_writes_codex_form_when_claude_try_fails"
  "link status names a Codex form it cannot render|t_link_status_names_codex_form_it_cannot_render"
  "link removes the forms of a renamed skill agent|t_link_removes_renamed_agent_forms"
  "link leaves an agent file it did not make|t_link_leaves_other_agent"
  "link writes Claude Code's rules file|t_link_writes_claude_rules"
  "link writes Codex's rules file|t_link_writes_codex_rules"
  "link writes Antigravity's rules file|t_link_writes_antigravity_rules"
  "link leaves a rules file of the user's own|t_link_leaves_own_rules_file"
  "link leaves a rules file it cannot write|t_link_leaves_rules_file_it_cannot_write"
  "link status names each rules file|t_link_status_names_each_rules_file"
  "link writes one claude entry per hook line|t_link_writes_claude_entry_per_hook_line"
  "link writes codex hook entries once|t_link_writes_codex_hook_entries_once"
  "link replaces a hook entry with an old path in its place|t_link_replaces_old_path_in_place"
  "link removes an owned entry no hook line asks for|t_link_removes_unasked_owned_entry"
  "link leaves a settings file that is not JSON|t_link_leaves_settings_not_json"
  "link's claude prompt entry prints the plain-style reminder|t_link_claude_prompt_entry_prints_reminder"
  "link leaves a hook file it cannot write|t_link_leaves_hook_file_it_cannot_write"
  "link writes through a linked hook file|t_link_writes_through_linked_hook_file"
  "link writes a tier-3 agent on each harness's own last try|t_link_writes_last_try"
  "link writes a shared agent's two forms|t_link_writes_shared_agent_forms"
  "link writes a skill agent's Codex form|t_link_writes_codex_form"
  "link leaves a Codex agent file it did not make|t_link_leaves_other_codex_agent"
  "link writes the Antigravity hook plugin once|t_link_writes_antigravity_plugin_once"
  "link's Antigravity hand-off runs the hook|t_link_antigravity_handoff_runs_hook"
  "link leaves an Antigravity plugin of that name it did not make|t_link_leaves_unmarked_antigravity_plugin"
  "link removes its Antigravity plugin when no hook line asks for one|t_link_removes_unasked_antigravity_plugin"
  "link writes no Antigravity plugin|t_link_writes_no_antigravity_plugin"
  "link stops when jq is missing|t_link_stops_without_jq"
  "link links the plugins folder into each T3 Antigravity folder|t_link_links_plugins_into_each_t3"
  "link status names every target ok|t_link_status_names_every_target_ok"
  "link status names missing and held targets|t_link_status_names_missing_and_held"
  "link status names a missing hook entry|t_link_status_names_missing_hook_entry"
  "link status writes nothing|t_link_status_writes_nothing"
  "link status names each file of an agent it cannot render|t_link_status_names_agent_it_cannot_render"
  "link status names a held Claude Code link under a held shared link|t_link_status_names_held_link_under_held_shared"
  "link status names no holder for its own dangling link|t_link_status_names_no_holder_for_own_dangling_link"
  "link status names no holder for Claude Code's relative dangling link|t_link_status_names_no_holder_for_relative_dangling_link"
  "link status names no holder for a T3 link to a missing plugins folder|t_link_status_names_no_holder_for_dangling_t3_plugins_link"
  "hooks link a skill on commit, checkout, and merge|t_hooks_link_committed_skill"
)
