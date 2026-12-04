# link.sh: the cases for scripts/link.sh and the post-commit, post-checkout,
# and post-merge hooks that run it. tests/run.sh sources this
# file after lib.sh and runs its cases.

# linked [<skill>...]: repo with skills/<skill>/SKILL.md for each, and empty
# skills and agents folders under the case's HOME.
linked() {
  repo; local n
  for n in "$@"; do mkdir -p "skills/$n"; printf -- '---\nname: %s\n---\n' "$n" > "skills/$n/SKILL.md"; done
  mkdir -p "$HOME/.agents/skills" "$HOME/.claude/skills" "$HOME/.claude/agents" "$HOME/.codex/agents" "$HOME/.gemini/config/skills"
}

link_sh() { run bash "${1:-scripts/link.sh}" "${@:2}"; }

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
  eq stdout "$(printf 'linked %s\nlinked %s\nlinked %s\nlinked %s\nwrote %s\nwrote %s\nwrote %s' "$HOME/.agents/skills/demo" "$HOME/.claude/skills/demo" "$HOME/.gemini/config/skills/demo" "$HOME/.t3/userdata/providers/antigravity/p1/config/plugins" \
    "$HOME/.claude/CLAUDE.md" "$HOME/.codex/AGENTS.md" "$HOME/.gemini/GEMINI.md")" "$out"
  eq "agents link" "$R/skills/demo" "$(readlink "$HOME/.agents/skills/demo")"
  eq "claude link" "$HOME/.agents/skills/demo" "$(readlink "$HOME/.claude/skills/demo")"
  eq "antigravity link" "$HOME/.agents/skills/demo" "$(readlink "$HOME/.gemini/config/skills/demo")"
  link_sh
  eq "second run" "" "$out$err"
}

t_link_follows_rename() {
  linked old; link_sh
  rm "$HOME/.claude/skills/old"; ln -s ../../.agents/skills/old "$HOME/.claude/skills/old"
  mv skills/old skills/new; link_sh
  eq exit 0 "$code"
  has stdout "unlinked $HOME/.agents/skills/old" "$out"
  has stdout "unlinked $HOME/.claude/skills/old" "$out"
  has stdout "linked $HOME/.claude/skills/new" "$out"
  has stdout "unlinked $HOME/.gemini/config/skills/old" "$out"
  has stdout "linked $HOME/.gemini/config/skills/new" "$out"
  eq "ls agents" new "$(ls "$HOME/.agents/skills")"
  eq "ls claude" new "$(ls "$HOME/.claude/skills")"
  eq "ls gskills" new "$(ls "$HOME/.gemini/config/skills")"
}

t_link_leaves_other_names() {
  linked demo gone; mkdir "$HOME/.agents/skills/demo"; ln -s "$T/elsewhere/gone" "$HOME/.agents/skills/gone"
  link_sh
  eq exit 0 "$code"
  has stderr "skip: $HOME/.agents/skills/demo is not this repo's demo" "$err"
  has stderr "skip: $HOME/.agents/skills/gone is a link to nothing, not made here" "$err"
  [ -d "$HOME/.agents/skills/demo" ] && [ ! -L "$HOME/.agents/skills/demo" ] || eq "agents/demo" "a folder" "changed"
  eq "gone link" "$T/elsewhere/gone" "$(readlink "$HOME/.agents/skills/gone")"
  eq "ls claude" "" "$(ls "$HOME/.claude/skills")"
}

t_link_skips_worktree() {
  linked demo; git add skills; git commit -qm skill
  git worktree add -q "$T/wt" -b wt; cp -R "$R/core/." "$T/wt/core/"; cd "$T/wt"; link_sh
  eq exit 0 "$code"
  eq output "" "$out$err"
  eq "ls agents" "" "$(ls "$HOME/.agents/skills")"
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
effort: high" "$(cat "$HOME/.claude/agents/helper.md")"
  has "codex model" 'model = "gpt-6.2-sol"
model_reasoning_effort = "medium"' "$(cat "$HOME/.codex/agents/helper.toml")"
}

t_link_writes_claude_form() {
  # Given: a skill with one agent file and a Codex openai.yaml
  linked demo; agent demo helper; printf 'interface: {}\n' > skills/demo/agents/openai.yaml
  # When
  link_sh
  # Then
  eq exit 0 "$code"
  has stdout "wrote $HOME/.claude/agents/helper.md" "$out"
  [ ! -L "$HOME/.claude/agents/helper.md" ] || eq "cagents/helper.md" "a file" "a link"
  eq "claude form" "$(printf '%s\n' '---' \
    '# Made by scripts/link.sh from skills/demo/agents/helper.md. Edit that file, not this one.' \
    'name: helper' 'description: Reviews one "demo" diff.' 'tools: Read, Grep, Glob, Bash' \
    'model: claude-haiku-5-5' 'effort: high' '---' 'Review the diff.' 'Match \d+ in "x".')" \
    "$(cat "$HOME/.claude/agents/helper.md")"
  eq "ls cagents" helper.md "$(ls "$HOME/.claude/agents")"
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
  has stdout "wrote $HOME/.codex/agents/helper.toml" "$out"
  eq "codex form" "$(printf '%s\n' \
    '# Made by scripts/link.sh from skills/demo/agents/helper.md. Edit that file, not this one.' \
    'name = "helper"' 'description = "Reviews one \"demo\" diff."' 'model = "gpt-6.1-terra"' \
    'model_reasoning_effort = "low"' 'developer_instructions = """' 'Review the diff.' \
    'Match \\d+ in "x".' '"""')" "$(cat "$HOME/.codex/agents/helper.toml")"
  link_sh
  eq "second run" "" "$out$err"
}

t_link_leaves_other_codex_agent() {
  # Given: a Codex agent file of the user's own holds the agent's name
  linked demo; agent demo helper; printf 'name = "mine"\n' > "$HOME/.codex/agents/helper.toml"
  # When
  link_sh
  # Then
  eq exit 0 "$code"
  has stderr "skip: $HOME/.codex/agents/helper.toml is not this repo's helper.toml" "$err"
  eq "own file" 'name = "mine"' "$(cat "$HOME/.codex/agents/helper.toml")"
}

t_link_keeps_agent_on_tier_model_none() {
  # Given: an agent linked, then its tier-1 Claude model set to none
  linked demo; agent demo helper; link_sh
  tier_row 1 '1\tnone\tgpt-6.1-terra low\tnone'
  # When
  link_sh
  # Then
  eq exit 0 "$code"
  has stderr "skip: skills/demo/agents/helper.md:5: tier 1 for claude: none is no model it can run" "$err"
  has "cagents/helper.md" "model: claude-haiku-5-5" "$(cat "$HOME/.claude/agents/helper.md")"
}

t_link_writes_codex_form_when_claude_try_fails() {
  # Given: an agent whose tier-1 Claude model is none and whose Codex model is good
  linked demo; agent demo helper
  tier_row 1 '1\tnone\tgpt-6.1-terra low\tnone'
  # When
  link_sh
  # Then
  eq exit 0 "$code"
  has "codex/helper.toml" 'model = "gpt-6.1-terra"' "$(cat "$HOME/.codex/agents/helper.toml")"
  [ ! -e "$HOME/.claude/agents/helper.md" ] || eq "cagents/helper.md" "none" "written"
}

t_link_status_names_codex_form_it_cannot_render() {
  # Given: everything linked, then the tier-1 Codex model set to none
  linked demo; agent demo helper; with_gate; link_sh
  tier_row 1 '1\tclaude-haiku-5-5 high\tnone\tnone'
  # When
  link_sh scripts/link.sh --status
  # Then
  eq "agent lines" "$(printf 'ok\tagent\tclaude\thelper\t%s\t%s\n' "$HOME/.claude/agents/helper.md" "$HOME/.claude/agents"
    printf 'stale\tagent\tcodex\thelper\t%s\t%s\t%s\n' "$HOME/.codex/agents/helper.toml" "$HOME/.codex/agents" "skills/demo/agents/helper.md:5: tier 1 for codex: none is no model it can run")" \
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
  has stdout "removed $HOME/.claude/agents/helper.md" "$out"
  has stdout "removed $HOME/.codex/agents/helper.toml" "$out"
  eq "ls cagents" aide.md "$(ls "$HOME/.claude/agents")"
  eq "ls codex" aide.toml "$(ls "$HOME/.codex/agents")"
}

t_link_writes_shared_agent_forms() {
  # Given: the shared explorer file
  linked demo; mkdir -p agents
  printf -- '---\n%s\n---\nFind the fact.\n' "${full_agent/name: helper/name: explorer}" > agents/explorer.md
  # When
  link_sh
  # Then
  eq exit 0 "$code"
  has stdout "wrote $HOME/.claude/agents/explorer.md" "$out"
  has stdout "wrote $HOME/.codex/agents/explorer.toml" "$out"
  eq "mark" "# Made by scripts/link.sh from agents/explorer.md. Edit that file, not this one." \
    "$(sed -n 2p "$HOME/.claude/agents/explorer.md")"
  link_sh
  eq "second run" "" "$out$err"
}

t_link_leaves_other_agent() {
  # Given: a file of the user's own holds the agent's name
  linked demo; agent demo helper; printf 'mine\n' > "$HOME/.claude/agents/helper.md"
  # When
  link_sh
  # Then
  eq exit 0 "$code"
  has stderr "skip: $HOME/.claude/agents/helper.md is not this repo's helper.md" "$err"
  eq "own file" mine "$(cat "$HOME/.claude/agents/helper.md")"
}

t_link_writes_claude_rules() {
  # Given: shared rules and Claude Code's own rules
  linked demo; printf 'Claude rule.\n' > rules/claude.md
  # When
  link_sh
  # Then
  eq "CLAUDE.md" "$(printf '# Made by scripts/link.sh from rules. Edit that file, not this one.\n\n@%s\n@%s' "$R/rules/shared.md" "$R/rules/claude.md")" "$(cat "$HOME/.claude/CLAUDE.md")"
}

t_link_writes_codex_rules() {
  # Given: shared rules and Codex's own rules
  linked demo; printf 'Codex rule.\n' > rules/codex.md
  # When
  link_sh; link_sh
  # Then
  eq "AGENTS.md and second run" "$(printf '# Made by scripts/link.sh from rules. Edit that file, not this one.\n\nRule one.\n\nCodex rule.')|" "$(cat "$HOME/.codex/AGENTS.md")|$out$err"
}

t_link_writes_antigravity_rules() {
  # Given: shared rules alone
  linked demo
  # When
  link_sh
  # Then
  eq "GEMINI.md" "$(printf '# Made by scripts/link.sh from rules. Edit that file, not this one.\n\n@[shared rules](%s)' "$R/rules/shared.md")" "$(cat "$HOME/.gemini/GEMINI.md")"
}

t_link_leaves_own_rules_file() {
  # Given: a CLAUDE.md of the user's own
  linked demo; printf 'mine\n' > "$HOME/.claude/CLAUDE.md"
  # When
  link_sh
  # Then
  eq "exit, skip, file" "0|skip: $HOME/.claude/CLAUDE.md is not this repo's CLAUDE.md|mine" \
    "$code|$(grep '^skip: .*CLAUDE' <<<"$err")|$(cat "$HOME/.claude/CLAUDE.md")"
}

t_link_leaves_rules_file_it_cannot_write() {
  # Given: a marked Codex copy with old text, in a folder no one may write
  linked demo
  printf '# Made by scripts/link.sh from rules. Edit that file, not this one.\nold\n' > "$HOME/.codex/AGENTS.md"; chmod 555 "$HOME/.codex"
  # When
  link_sh
  # Then
  chmod 755 "$HOME/.codex"
  eq "exit, skip, file" "0|skip: cannot write $HOME/.codex/AGENTS.md|old" \
    "$code|$(grep '^skip: cannot' <<<"$err")|$(sed -n 2p "$HOME/.codex/AGENTS.md")"
}

t_link_status_names_each_rules_file() {
  # Given: the rules files written, then the shared rules changed and GEMINI.md gone
  linked demo; link_sh
  printf 'Rule two.\n' >> rules/shared.md; rm "$HOME/.gemini/GEMINI.md"
  # When
  link_sh scripts/link.sh --status
  # Then
  eq "rules lines" "$(status_lines "ok rules claude CLAUDE.md $HOME/.claude/CLAUDE.md $HOME/.claude" "stale rules codex AGENTS.md $HOME/.codex/AGENTS.md $HOME/.codex" \
    "missing rules antigravity GEMINI.md $HOME/.gemini/GEMINI.md $HOME/.gemini")" "$(grep "$(printf '\trules\t')" <<<"$out")"
}

t_link_writes_claude_entry_per_hook_line() {
  # Given: a hook with two claude lines, and a settings file with a key and a
  # hook of the user's own
  linked demo; hook demo 'claude PreToolUse Bash timeout=10' 'claude Stop'
  printf '%s' '{"model":"opus","hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"mine.sh"}]}]}}' > "$HOME/.claude/settings.json"
  # When
  link_sh
  # Then
  eq settings '{"model":"opus","hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"mine.sh"}]},{"matcher":"Bash","hooks":[{"type":"command","command":"bash '"'$R/hooks/demo.sh'"' claude","timeout":10}]}],"Stop":[{"hooks":[{"type":"command","command":"bash '"'$R/hooks/demo.sh'"' claude","timeout":5}]}]}}' \
    "$(jq -c . "$HOME/.claude/settings.json")"
}

t_link_writes_codex_hook_entries_once() {
  # Given: a hook with a codex line, and no codex hooks file
  linked demo; hook demo 'codex UserPromptSubmit'
  # When
  link_sh; link_sh
  # Then
  eq "hooks and second run" '{"hooks":{"UserPromptSubmit":[{"hooks":[{"type":"command","command":"bash '"'$R/hooks/demo.sh'"' codex","timeout":5}]}]}}|' \
    "$(jq -c . "$HOME/.codex/hooks.json")|$out$err"
}

t_link_replaces_old_path_in_place() {
  # Given: the hook's entry from an old path, before a group of the user's own
  linked demo; hook demo 'claude PreToolUse Bash'
  printf '%s' '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"bash '"'/old/.agents/hooks/demo.sh'"' claude","timeout":10}]},{"matcher":"Bash","hooks":[{"type":"command","command":"mine.sh"}]}]}}' > "$HOME/.claude/settings.json"
  # When
  link_sh
  # Then
  eq settings '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"bash '"'$R/hooks/demo.sh'"' claude","timeout":5}]},{"matcher":"Bash","hooks":[{"type":"command","command":"mine.sh"}]}]}}' \
    "$(jq -c . "$HOME/.claude/settings.json")"
}

t_link_removes_unasked_owned_entry() {
  # Given: a gone hook's command beside one of the user's own, and an old
  # claude entry of a hook that has no claude line
  linked demo; hook demo 'codex Stop'
  printf '%s' '{"hooks":{"PreToolUse":[{"matcher":"Agent","hooks":[{"type":"command","command":"bash '"'$R/hooks/gone.sh'"' claude"},{"type":"command","command":"audit.sh"}]}],"Stop":[{"hooks":[{"type":"command","command":"bash '"'/old/hooks/demo.sh'"' claude"}]}]}}' > "$HOME/.claude/settings.json"
  # When
  link_sh
  # Then
  eq settings '{"hooks":{"PreToolUse":[{"matcher":"Agent","hooks":[{"type":"command","command":"audit.sh"}]}]}}' \
    "$(jq -c . "$HOME/.claude/settings.json")"
}

t_link_owns_command_with_spaced_path() {
  # Given: the repo in a folder whose name holds a space, and a gone hook's
  # command, its path quoted, beside one of the user's own
  linked demo; hook demo 'codex Stop'
  cd "$T"; mv repo "my repo"; R="$T/my repo"; cd "$R"
  jq -n --arg c "bash '$R/hooks/gone.sh' claude" \
    '{hooks: {PreToolUse: [{matcher: "Agent", hooks: [{type: "command", command: $c}, {type: "command", command: "audit.sh"}]}]}}' > "$HOME/.claude/settings.json"
  # When
  link_sh
  # Then
  eq settings '{"hooks":{"PreToolUse":[{"matcher":"Agent","hooks":[{"type":"command","command":"audit.sh"}]}]}}' \
    "$(jq -c . "$HOME/.claude/settings.json")"
}

t_link_status_and_fix_agree_on_shared_group() {
  # Given: the repo's hook command inside a group with one of the user's own
  linked demo; hook demo 'claude PreToolUse Bash'
  jq -n --arg c "bash '$R/hooks/demo.sh' claude" \
    '{hooks: {PreToolUse: [{matcher: "Bash", hooks: [{type: "command", command: "mine.sh"}, {type: "command", command: $c, timeout: 5}]}]}}' > "$HOME/.claude/settings.json"
  # When
  link_sh scripts/link.sh --status; local st; st="$(awk -F '\t' '$2 == "hook" && $3 == "claude" { print $1 }' <<<"$out")"
  link_sh
  # Then
  eq "status|fix" "stale|wrote $HOME/.claude/settings.json" "$st|$(grep -Fx "wrote $HOME/.claude/settings.json" <<<"$out")"
}

t_link_leaves_settings_not_json() {
  # Given: a hook with a claude line, and settings that are not JSON
  linked demo; hook demo 'claude Stop'
  printf 'not json\n' > "$HOME/.claude/settings.json"
  # When
  link_sh
  # Then
  eq "exit, skip, file" "0|skip: $HOME/.claude/settings.json is not JSON|not json" \
    "$code|$(grep '^skip: .*JSON' <<<"$err")|$(cat "$HOME/.claude/settings.json")"
}

t_link_claude_prompt_entry_prints_turn_reminder() {
  # Given: this checkout's hooks, linked
  linked demo; with_gate; link_sh
  local cmd; cmd="$(jq -r '.hooks.UserPromptSubmit[].hooks[].command | select(contains("/turn-reminder.sh"))' "$HOME/.claude/settings.json")"
  # When
  run bash -c "$cmd" <<<'{"prompt":"hi"}'
  # Then
  eq stdout "$(printf '%s\n' 'Reminder for this turn:' '- If this message is a question, answer it and change nothing.' '- Check each piece of prose against the 6 Orwell writing rules before you send it.')" "$out"
}

t_link_leaves_hook_file_it_cannot_write() {
  # Given: the codex hooks file is a link into a folder no one may write
  linked demo; hook demo 'codex Stop'
  mkdir "$T/ro"; printf '{}' > "$T/ro/hooks.json"; ln -s "$T/ro/hooks.json" "$HOME/.codex/hooks.json"; chmod 555 "$T/ro"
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
  printf '%s' '{"model":"opus"}' > "$T/dot/settings.json"; ln -s "$T/dot/settings.json" "$HOME/.claude/settings.json"
  # When
  link_sh
  # Then
  eq exit 0 "$code"
  eq link "$T/dot/settings.json" "$(readlink "$HOME/.claude/settings.json")"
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
    "$(jq -c . "$HOME/.gemini/config/plugins/skills-hooks/hooks.json")|$out$err"
}

t_link_antigravity_handoff_runs_hook() {
  # Given: a hook that prints its harness argument, linked
  linked demo; hook demo 'antigravity Stop'; printf '%s\n' 'printf "%s\n" "$1"' >> hooks/demo.sh; link_sh
  # When
  run bash -c 'cd "$1" && ./run-hook.sh demo' _ "$HOME/.gemini/config/plugins/skills-hooks" <<<'{}'
  # Then
  eq stdout antigravity "$out"
}

t_link_leaves_unmarked_antigravity_plugin() {
  # Given: a skills-hooks plugin of the user's own
  linked demo; hook demo 'antigravity Stop'
  mkdir -p "$HOME/.gemini/config/plugins/skills-hooks"; printf '%s' '{"name":"skills-hooks"}' > "$HOME/.gemini/config/plugins/skills-hooks/plugin.json"
  # When
  link_sh
  # Then
  eq "skip, files, plugin.json" "skip: $HOME/.gemini/config/plugins/skills-hooks is not this repo's skills-hooks plugin|plugin.json|{\"name\":\"skills-hooks\"}" \
    "$(grep '^skip: .*skills-hooks' <<<"$err")|$(ls -A "$HOME/.gemini/config/plugins/skills-hooks")|$(cat "$HOME/.gemini/config/plugins/skills-hooks/plugin.json")"
}

t_link_removes_unasked_antigravity_plugin() {
  # Given: the plugin written, then the hook's only line moved to claude
  linked demo; hook demo 'antigravity Stop'; link_sh; hook demo 'claude Stop'
  # When
  link_sh
  # Then
  eq "plugin gone, removed line" "gone|removed $HOME/.gemini/config/plugins/skills-hooks" \
    "$([ -e "$HOME/.gemini/config/plugins/skills-hooks" ] && echo there || echo gone)|$(grep '^removed .*skills-hooks' <<<"$out")"
}

# old_plugin: the "skills" Antigravity plugin an earlier link.sh wrote, with
# helper's agent file, the plugin.json, and the gate's hooks.json.
old_plugin() {
  mkdir -p "$HOME/.gemini/config/plugins/skills/agents"
  printf -- '---\n# Made by scripts/link.sh from skills/demo/agents/helper.md. Edit that file, not this one.\nname: helper\n---\n' \
    > "$HOME/.gemini/config/plugins/skills/agents/helper.md"
  printf '%s\n' '{' '  "name": "skills",' \
    '  "description": "The skill agents of the skills repo, written by its scripts/link.sh."' '}' > "$HOME/.gemini/config/plugins/skills/plugin.json"
  printf '%s' '{"subagent-gate":{"PreToolUse":[]}}' > "$HOME/.gemini/config/plugins/skills/hooks.json"
}

t_link_writes_no_antigravity_plugin() {
  # Given: a skill with one agent file, and a hook with no antigravity line
  linked demo; agent demo helper; hook demo 'claude Stop'
  # When
  link_sh
  # Then
  eq plugins "" "$(ls -A "$HOME/.gemini/config/plugins")"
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
  eq files "$HOME/.gemini/config/plugins/skills/agents/helper.md
$HOME/.gemini/config/plugins/skills/hooks.json
$HOME/.gemini/config/plugins/skills/plugin.json" "$(find "$HOME/.gemini/config/plugins/skills" -type f | sort)"
}

t_link_links_plugins_into_each_t3() {
  # Given: two T3 Antigravity folders and no plugins folder yet
  linked demo; mkdir -p "$HOME/.t3/userdata/providers/antigravity/p2/config"
  # When
  link_sh
  # Then
  eq exit 0 "$code"
  eq "p1 plugins" "$HOME/.gemini/config/plugins" "$(readlink "$HOME/.t3/userdata/providers/antigravity/p1/config/plugins")"
  eq "p2 plugins" "$HOME/.gemini/config/plugins" "$(readlink "$HOME/.t3/userdata/providers/antigravity/p2/config/plugins")"
  [ -d "$HOME/.gemini/config/plugins" ] || eq "gplugins" "a folder" "missing"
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
  eq stdout "$(status_lines "ok skill shared demo $HOME/.agents/skills/demo $HOME/.agents/skills" "ok skill claude demo $HOME/.claude/skills/demo $HOME/.claude/skills" \
    "ok skill antigravity demo $HOME/.gemini/config/skills/demo $HOME/.gemini/config/skills" "ok agent claude helper $HOME/.claude/agents/helper.md $HOME/.claude/agents" \
    "ok agent codex helper $HOME/.codex/agents/helper.toml $HOME/.codex/agents" "ok hook claude demo $HOME/.claude/settings.json $HOME/.claude" \
    "ok hook codex demo $HOME/.codex/hooks.json $HOME/.codex" "ok hook antigravity demo $HOME/.gemini/config/plugins/skills-hooks/hooks.json $HOME/.gemini/config/plugins" "ok plugins antigravity plugins $HOME/.t3/userdata/providers/antigravity/p1/config/plugins $HOME/.t3/userdata/providers/antigravity/p1" \
    "ok rules claude CLAUDE.md $HOME/.claude/CLAUDE.md $HOME/.claude" "ok rules codex AGENTS.md $HOME/.codex/AGENTS.md $HOME/.codex" "ok rules antigravity GEMINI.md $HOME/.gemini/GEMINI.md $HOME/.gemini")" "$out"
}

t_link_status_names_missing_and_held() {
  # Given: everything linked, then Claude Code's skill link gone, a Codex
  # agent file of the user's own, and Claude Code settings that are not JSON
  linked demo; agent demo helper; hook demo 'claude PreToolUse Bash' 'codex Stop'; link_sh
  rm "$HOME/.claude/skills/demo"; printf 'mine\n' > "$HOME/.codex/agents/helper.toml"; printf 'not json\n' > "$HOME/.claude/settings.json"
  # When
  link_sh scripts/link.sh --status
  # Then
  eq "lines 2, 5, 6" "$(printf 'missing\tskill\tclaude\tdemo\t%s\t%s\n' "$HOME/.claude/skills/demo" "$HOME/.claude/skills"
    printf 'stale\tagent\tcodex\thelper\t%s\t%s\t%s\n' "$HOME/.codex/agents/helper.toml" "$HOME/.codex/agents" "$HOME/.codex/agents/helper.toml is not this repo's helper.toml"
    printf 'stale\thook\tclaude\tdemo\t%s\t%s\t%s\n' "$HOME/.claude/settings.json" "$HOME/.claude" "$HOME/.claude/settings.json is not JSON")" \
    "$(sed -n '2p;5p;6p' <<<"$out")"
}

t_link_status_names_agent_it_cannot_render() {
  # Given: everything linked, then a second agent with no tier line
  linked demo; agent demo helper; with_gate; link_sh
  agent demo helper2; grep -v '^tier: 1$' skills/demo/agents/helper2.md > skills/demo/agents/helper2.md.new; mv skills/demo/agents/helper2.md.new skills/demo/agents/helper2.md
  # When
  link_sh scripts/link.sh --status
  # Then
  eq "helper2 lines" "$(for l in "claude $HOME/.claude/agents/helper2.md $HOME/.claude/agents" "codex $HOME/.codex/agents/helper2.toml $HOME/.codex/agents"; do
      read -r h p f <<<"$l"; printf 'missing\tagent\t%s\thelper2\t%s\t%s\tskills/demo/agents/helper2.md:6: no tier line\n' "$h" "$p" "$f"; done)" \
    "$(grep helper2 <<<"$out")"
}

t_link_status_names_held_link_under_held_shared() {
  # Given: everything linked, then folders of the user's own in place of the
  # shared skill link and of Claude Code's
  linked demo; link_sh
  rm "$HOME/.agents/skills/demo" "$HOME/.claude/skills/demo"; mkdir "$HOME/.agents/skills/demo" "$HOME/.claude/skills/demo"
  # When
  link_sh scripts/link.sh --status
  # Then
  eq claude "$(printf 'stale\tskill\tclaude\tdemo\t%s\t%s\t%s' "$HOME/.claude/skills/demo" "$HOME/.claude/skills" "$HOME/.claude/skills/demo is not this repo's demo")" \
    "$(awk -F '\t' '$2 == "skill" && $3 == "claude"' <<<"$out")"
}

t_link_status_names_no_holder_for_own_dangling_link() {
  # Given: everything linked, then the shared skill link pointed at a folder
  # that is gone
  linked demo; link_sh
  rm "$HOME/.agents/skills/demo"; ln -s "$T/gone/skills/demo" "$HOME/.agents/skills/demo"
  # When
  link_sh scripts/link.sh --status
  # Then
  eq "skill lines" "$(printf 'stale\tskill\tshared\tdemo\t%s\t%s\t%s\n' "$HOME/.agents/skills/demo" "$HOME/.agents/skills" "$HOME/.agents/skills/demo is a link to nothing, not made here"
    status_lines "stale skill claude demo $HOME/.claude/skills/demo $HOME/.claude/skills" "stale skill antigravity demo $HOME/.gemini/config/skills/demo $HOME/.gemini/config/skills")" \
    "$(awk -F '\t' '$2 == "skill"' <<<"$out")"
}

t_link_status_names_no_holder_for_relative_dangling_link() {
  # Given: everything linked, then Claude Code's skill link in the relative
  # form, pointing to nothing
  linked demo; link_sh
  rm "$HOME/.agents/skills/demo" "$HOME/.claude/skills/demo"; ln -s ../../.agents/skills/demo "$HOME/.claude/skills/demo"
  # When
  link_sh scripts/link.sh --status
  # Then
  eq claude "$(status_lines "stale skill claude demo $HOME/.claude/skills/demo $HOME/.claude/skills")" \
    "$(awk -F '\t' '$2 == "skill" && $3 == "claude"' <<<"$out")"
}

t_link_status_names_no_holder_for_dangling_t3_plugins_link() {
  # Given: everything linked, then the plugins folder gone
  linked demo; link_sh
  rm -rf "$HOME/.gemini/config/plugins"
  # When
  link_sh scripts/link.sh --status
  # Then
  eq plugins "$(status_lines "stale plugins antigravity plugins $HOME/.t3/userdata/providers/antigravity/p1/config/plugins $HOME/.t3/userdata/providers/antigravity/p1")" \
    "$(awk -F '\t' '$2 == "plugins"' <<<"$out")"
}

t_link_status_names_missing_hook_entry() {
  # Given: a hook with a claude and an antigravity line, and no settings file
  # or plugin
  linked demo; hook demo 'claude Stop' 'antigravity Stop'
  # When
  link_sh scripts/link.sh --status
  # Then
  eq "hook lines" "$(printf 'missing\thook\tclaude\tdemo\t%s\t%s\n' "$HOME/.claude/settings.json" "$HOME/.claude"
    printf 'missing\thook\tantigravity\tdemo\t%s\t%s' "$HOME/.gemini/config/plugins/skills-hooks/hooks.json" "$HOME/.gemini/config/plugins")" \
    "$(awk -F '\t' '$2 == "hook"' <<<"$out")"
}

t_link_status_names_plugin_hooks_not_json() {
  # Given: everything linked, then the plugin's hooks.json not JSON
  linked demo; hook demo 'antigravity Stop'; link_sh
  local p="$HOME/.gemini/config/plugins/skills-hooks"; printf 'not json\n' > "$p/hooks.json"
  # When
  link_sh scripts/link.sh --status
  # Then
  eq "hook line" "$(printf 'stale\thook\tantigravity\tdemo\t%s\t%s\t%s' "$p/hooks.json" "$HOME/.gemini/config/plugins" "$p/hooks.json is not JSON")" \
    "$(awk -F '\t' '$2 == "hook"' <<<"$out")"
}

t_link_writes_plugin_hooks_not_json_again() {
  # Given: everything linked, then the plugin's hooks.json not JSON
  linked demo; hook demo 'antigravity Stop'; link_sh
  local p="$HOME/.gemini/config/plugins/skills-hooks"; printf 'not json\n' > "$p/hooks.json"
  # When
  link_sh
  # Then
  eq "wrote, hooks" "wrote $p/hooks.json|{\"skills-hooks\":{\"Stop\":[{\"command\":\"./run-hook.sh demo\",\"timeout\":5}]}}" \
    "$(grep -Fx "wrote $p/hooks.json" <<<"$out")|$(jq -c . "$p/hooks.json")"
}

t_link_status_names_unasked_plugin_hooks_not_json() {
  # Given: the plugin written, its hooks.json then not JSON, and the hook's only line moved to claude
  linked demo; hook demo 'antigravity Stop'; link_sh
  local p="$HOME/.gemini/config/plugins/skills-hooks"; printf 'not json\n' > "$p/hooks.json"
  hook demo 'claude Stop'
  # When
  link_sh scripts/link.sh --status
  # Then
  eq "plugin line" "$(printf 'stale\thook\tantigravity\tskills-hooks\t%s\t%s\t%s' "$p/hooks.json" "$HOME/.gemini/config/plugins" "$p/hooks.json is not JSON")" \
    "$(awk -F '\t' '$2 == "hook" && $3 == "antigravity"' <<<"$out")"
}

t_link_removes_unasked_plugin_hooks_not_json() {
  # Given: the plugin written, its hooks.json then not JSON, and the hook's only line moved to claude
  linked demo; hook demo 'antigravity Stop'; link_sh
  local p="$HOME/.gemini/config/plugins/skills-hooks"; printf 'not json\n' > "$p/hooks.json"
  hook demo 'claude Stop'
  # When
  link_sh
  # Then
  eq "plugin gone, removed line" "gone|removed $p" \
    "$([ -e "$p" ] && echo there || echo gone)|$(grep -Fx "removed $p" <<<"$out")"
}

t_link_status_writes_nothing() {
  # Given: everything linked, then Claude Code's skill link gone
  linked demo; agent demo helper; with_gate; link_sh
  rm "$HOME/.claude/skills/demo"
  # When
  link_sh scripts/link.sh --status
  # Then
  [ ! -e "$HOME/.claude/skills/demo" ] && [ ! -L "$HOME/.claude/skills/demo" ] || eq "claude/demo" "absent" "present"
}

t_hooks_link_committed_skill() {
  linked; git config core.hooksPath scripts/git-hooks
  local main; main="$(git branch --show-current)"
  mkdir -p skills/demo; printf -- '---\nname: demo\ndescription: d\n---\n' > skills/demo/SKILL.md
  printf '# demo\n## Use it when\n## What you get\n## Needs\n## Fits with\n' > skills/demo/README.md
  git add skills; git commit -qm demo
  eq "after commit" "$R/skills/demo" "$(readlink "$HOME/.agents/skills/demo")"
  git checkout -q -b side HEAD~1
  eq "after checkout" "" "$(ls "$HOME/.agents/skills")"
  git merge -q "$main"
  eq "after merge" "$HOME/.agents/skills/demo" "$(readlink "$HOME/.claude/skills/demo")"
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
  "link owns a hook command whose quoted path holds a space|t_link_owns_command_with_spaced_path"
  "link status and fix agree on a repo command in a user's group|t_link_status_and_fix_agree_on_shared_group"
  "link leaves a settings file that is not JSON|t_link_leaves_settings_not_json"
  "link's claude prompt entry prints the turn reminder|t_link_claude_prompt_entry_prints_turn_reminder"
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
  "link status names a plugin hooks.json that is not JSON|t_link_status_names_plugin_hooks_not_json"
  "link writes a plugin hooks.json that is not JSON again|t_link_writes_plugin_hooks_not_json_again"
  "link status names an unasked plugin whose hooks.json is not JSON|t_link_status_names_unasked_plugin_hooks_not_json"
  "link removes an unasked plugin whose hooks.json is not JSON|t_link_removes_unasked_plugin_hooks_not_json"
  "link status writes nothing|t_link_status_writes_nothing"
  "link status names each file of an agent it cannot render|t_link_status_names_agent_it_cannot_render"
  "link status names a held Claude Code link under a held shared link|t_link_status_names_held_link_under_held_shared"
  "link status names no holder for its own dangling link|t_link_status_names_no_holder_for_own_dangling_link"
  "link status names no holder for Claude Code's relative dangling link|t_link_status_names_no_holder_for_relative_dangling_link"
  "link status names no holder for a T3 link to a missing plugins folder|t_link_status_names_no_holder_for_dangling_t3_plugins_link"
  "hooks link a skill on commit, checkout, and merge|t_hooks_link_committed_skill"
)
