# check.sh: the cases for scripts/check.sh and the pre-commit and commit-msg
# hooks that run it. tests/run.sh sources this file after lib.sh and runs its
# cases. Every leak string below is joined from two halves at runtime, so this
# file holds nothing check.sh flags.

mac_home="/Us""ers/alice"
linux_home="/ho""me/bob"
email="alice""@""example.com"
word="zebra""corn"; Word="Zebra""corn"

# hooked [<word>...]: repo, with the pre-commit hook on and, when words are
# given, a private word list (a comment and a blank line first) in .git/info.
hooked() {
  repo; git config core.hooksPath scripts/git-hooks
  [ $# -gt 0 ] || return 0
  printf '# test\n\n' > "$(git rev-parse --git-common-dir)/info/private-words"
  printf '%s\n' "$@" >> "$(git rev-parse --git-common-dir)/info/private-words"
}

# flagged <problem>: the check failed, and this is its first problem.
flagged() { eq "exit and stderr line 1" "1|$1" "$code|$(sed -n 1p <<<"$err")"; }

# reports <problem>: the check failed, and this is one of its problems.
reports() { eq exit 1 "$code"; has stderr "$1" "$err"; }

# stopped <problem> [<commits>]: a hook stopped the commit for this problem, so
# the repo still has that many commits, 1 when none is given.
stopped() {
  [ "$code" -ne 0 ] || eq exit "not 0" "$code"
  has stderr "$1" "$err"
  eq commits "${2:-1}" "$(git rev-list --count HEAD)"
}

# check_all: commit every change, then check the whole repo.
check_all() { git add -A; git commit -qm files; run bash scripts/check.sh; }

t_flags_home_path() {
  repo; printf 'hello\nsee %s/x\n' "$mac_home" > notes.md
  run bash scripts/check.sh notes.md
  flagged "notes.md:2: home path: $mac_home"
  eq "last stderr line" "check: 1 problem(s) found" "$(printf '%s\n' "$err" | tail -1)"
}

t_flags_linux_home_path() {
  repo; printf 'cd %s\n' "$linux_home" > notes.md
  run bash scripts/check.sh notes.md
  flagged "notes.md:1: home path: $linux_home"
}

t_passes_clean_file() {
  repo; printf 'see ~/development/x\n' > notes.md
  run bash scripts/check.sh notes.md
  eq exit 0 "$code"
  eq stdout "check: clean" "$out"
}

t_flags_email() {
  repo; printf 'mail %s\n' "$email" > notes.md
  run bash scripts/check.sh notes.md
  flagged "notes.md:1: email: $email"
}

t_hook_stops_private_word() {
  hooked "$word"; printf 'hello\na %s here\n' "$Word" > notes.md; git add notes.md
  run git commit -m test
  stopped "notes.md:2: private word: $Word"
}

t_hook_stops_home_path() {
  hooked; printf 'see %s/x\n' "$mac_home" > notes.md; git add notes.md
  run git commit -m test
  stopped "notes.md:1: home path: $mac_home"
}

# misplaced_test <folder>: a commit of a test file in that folder is stopped.
misplaced_test() {
  # Given: a test file in the folder, staged
  hooked; mkdir -p "$1/tests"; printf 'echo hi\n' > "$1/tests/a.sh"; git add -f "$1/tests/a.sh"
  # When
  run git commit -m test
  # Then
  stopped "$1/tests/a.sh: test file in"
}

t_hook_stops_test_in_skill_folder() { misplaced_test skills/demo; }
t_hook_stops_test_in_core() { misplaced_test core/x; }
t_hook_stops_test_in_agents() { misplaced_test agents; }
t_hook_stops_test_in_hooks() { misplaced_test hooks; }

t_flags_private_word_in_path() {
  hooked skills/secretskill; mkdir -p skills/secretskill
  printf 'hi\n' > skills/secretskill/SKILL.md; git add skills
  run bash scripts/check.sh --staged
  reports "skills/secretskill/SKILL.md: private word in path: skills/secretskill"
}

t_tree_scans_tracked_files() {
  repo; printf 'hello\n' > a.md; printf 'mail %s\n' "$email" > b.md
  git add a.md b.md; git commit -qm files
  run env PRIVATE_WORDS=/dev/null bash scripts/check.sh
  reports "b.md:1: email: $email"
}

t_scans_path_from_subfolder() {
  repo; mkdir sub; printf 'hello\n' > notes.md; printf 'mail %s\n' "$email" > sub/notes.md
  cd sub; run bash ../scripts/check.sh notes.md
  flagged "sub/notes.md:1: email: $email"
}

t_flags_missing_own_path() {
  repo; mkdir -p skills/demo/scripts; printf 'hi\n' > skills/demo/scripts/ok.sh
  printf 'run `scripts/ok.sh`\nrun `scripts/nope.sh`\n' > skills/demo/SKILL.md
  run bash scripts/check.sh skills
  flagged "skills/demo/SKILL.md:2: missing path: scripts/nope.sh"
  eq "last stderr line" "check: 1 problem(s) found" "$(printf '%s\n' "$err" | tail -1)"
}

t_flags_missing_skill_path() {
  repo; mkdir -p skills/a; printf 'read `../nope/SKILL.md`\n' > skills/a/SKILL.md
  run bash scripts/check.sh skills
  flagged "skills/a/SKILL.md:1: missing path: ../nope/SKILL.md"
}

t_hook_stops_missing_path() {
  hooked; mkdir -p skills/demo; printf 'see `../nope/SKILL.md`\n' > skills/demo/SKILL.md; git add skills
  run git commit -m test
  stopped "skills/demo/SKILL.md:1: missing path: ../nope/SKILL.md"
}

t_flags_harness_branch_in_skill() {
  # Given: a skill line that branches on one harness
  repo; skill demo 'In Codex, run it twice.'
  # When
  check_all
  # Then
  reports "skills/demo/SKILL.md:6: harness branch: In Codex"
}

t_flags_harness_branch_in_core() {
  # Given: a core file that branches on one harness
  repo; mkdir -p core; printf 'Run it in Claude Code only.\n' > core/notes.md; git add -f core/notes.md
  # When
  check_all
  # Then
  reports "core/notes.md:1: harness branch: in Claude Code"
}

t_hook_stops_harness_branch() {
  # Given: the hook on, and a staged skill line that branches on one harness
  hooked; skill demo 'In Codex, run it twice.'; git add skills
  # When
  run git commit -m test
  # Then
  stopped "skills/demo/SKILL.md:6: harness branch: In Codex"
}

t_flags_skill_tool_in_skill() {
  # Given: a skill line that names one harness's tool to start a skill
  repo; skill demo 'Then invoke to-issue with the Skill tool.'
  # When
  check_all
  # Then
  reports "skills/demo/SKILL.md:6: harness tool: with the Skill tool"
}

# skill_md <name>: skills/<name>/SKILL.md with a frontmatter whose name is
# the folder and whose description is not empty.
skill_md() {
  mkdir -p "skills/$1"
  printf -- '---\nname: %s\ndescription: A %s skill.\n---\n# %s\n' "$1" "$1" "$1" > "skills/$1/SKILL.md"
}

# skill <name> [<line>]: skills/<name> with a SKILL.md, plus <line> when
# given, and a README that has the four template headings.
skill() {
  skill_md "$1"
  [ $# -lt 2 ] || printf '%s\n' "$2" >> "skills/$1/SKILL.md"
  printf '# %s\n\n## Use it when\n\n## What you get\n\n## Needs\n\n## Fits with\n' "$1" > "skills/$1/README.md"
}

# readme <heading>...: skills/demo with a SKILL.md and a README that has
# these `## ` headings.
readme() {
  skill_md demo
  printf '# demo\n' > skills/demo/README.md
  for h in "$@"; do printf '\n## %s\n' "$h" >> skills/demo/README.md; done
}

# demo_skill: skills/demo with a SKILL.md and a README that has the template
# headings, Credits included.
demo_skill() { readme "Use it when" "What you get" "Needs" "Fits with" "Credits"; }

# notices <path> <level>: THIRD_PARTY_NOTICES.md for upstream acme/tools with
# one row, on line 5, for that path at that level.
notices() {
  printf '## acme/tools\n\n| Skill or file | Upstream path | Level |\n|---|---|---|\n| `%s` | `x/demo` | %s |\n' "$1" "$2" > THIRD_PARTY_NOTICES.md
}

t_flags_copy_without_license() {
  repo; demo_skill; notices skills/demo copy
  check_all
  flagged "THIRD_PARTY_NOTICES.md:5: missing license: skills/demo/LICENSE"
}

t_flags_core_row_without_license() {
  repo; mkdir -p core; printf 'hi\n' > core/x.md
  notices core/x.md "heavy adaptation"; git add -f core/x.md
  check_all
  flagged "THIRD_PARTY_NOTICES.md:5: missing license: core/LICENSE-acme"
}

t_hook_stops_row_without_license() {
  hooked; demo_skill; notices skills/demo copy; git add -A
  run git commit -m test
  stopped "THIRD_PARTY_NOTICES.md:5: missing license: skills/demo/LICENSE"
}

t_flags_missing_shared_rules() {
  # Given: a repo with no rules/shared.md
  repo; git rm -q rules/shared.md; git commit -qm rm
  # When
  run bash scripts/check.sh
  # Then
  flagged "rules/shared.md: missing or empty"
}

t_flags_empty_shared_rules() {
  # Given: a repo whose rules/shared.md holds only a blank line
  repo; printf '\n' > rules/shared.md
  # When
  check_all
  # Then
  flagged "rules/shared.md: missing or empty"
}

t_flags_skill_without_readme() {
  repo; mkdir -p skills/demo; printf '# demo\n' > skills/demo/SKILL.md
  check_all
  flagged "skills/demo: missing file: README.md"
}

t_flags_missing_heading() {
  repo; readme "Use it when" "What you get" "Fits with"
  check_all
  flagged "skills/demo/README.md: missing heading: ## Needs"
}

t_flags_listed_without_credits() {
  repo; skill demo; printf 'MIT\n' > skills/demo/LICENSE
  notices skills/demo copy
  check_all
  flagged "skills/demo/README.md: missing heading: ## Credits"
}

t_flags_listed_file_without_credits() {
  repo; skill demo; printf 'MIT\n' > skills/demo/LICENSE
  notices skills/demo/references/x.md copy
  check_all
  flagged "skills/demo/README.md: missing heading: ## Credits"
}

t_flags_no_frontmatter() {
  repo; skill demo; printf '# demo\n' > skills/demo/SKILL.md
  check_all
  flagged "skills/demo/SKILL.md: missing frontmatter"
}

t_flags_name_not_folder() {
  repo; skill demo
  printf -- '---\nname: other\ndescription: A demo skill.\n---\n' > skills/demo/SKILL.md
  check_all
  flagged "skills/demo/SKILL.md: name does not match folder: other"
}

t_flags_empty_description() {
  repo; skill demo
  printf -- '---\nname: demo\ndescription: ""\n---\n' > skills/demo/SKILL.md
  check_all
  flagged "skills/demo/SKILL.md: empty description"
}

# header <frontmatter lines>: repo with skills/demo, its README headings, and a
# SKILL.md of `---`, these lines, `---`, committed; then run check.sh.
header() {
  repo; skill demo
  printf -- '---\n%s\n---\n' "$1" > skills/demo/SKILL.md
  check_all
}

# invocation <lock line> <yaml text>: repo with skills/demo, its README
# headings, a SKILL.md with <lock line> in its frontmatter when not empty, and
# skills/demo/agents/openai.yaml of <yaml text> when not empty, committed;
# then run check.sh.
invocation() {
  repo; skill demo
  { printf -- '---\nname: demo\ndescription: A demo skill.\n'
    [ -z "$1" ] || printf '%s\n' "$1"
    printf -- '---\n'; } > skills/demo/SKILL.md
  if [ -n "$2" ]; then mkdir -p skills/demo/agents; printf '%s\n' "$2" > skills/demo/agents/openai.yaml; fi
  check_all
}

t_flags_locked_without_codex_file() {
  # Given: SKILL.md locks the skill, and it has no Codex file
  # When
  invocation 'disable-model-invocation: true' ''
  # Then
  reports "skills/demo/agents/openai.yaml: missing file: SKILL.md sets disable-model-invocation: true"
}

t_flags_locked_codex_free() {
  # Given: SKILL.md locks the skill, and its Codex file has no policy
  # When
  invocation 'disable-model-invocation: true' "$(printf 'interface:\n  display_name: "Demo"')"
  # Then
  reports "skills/demo/agents/openai.yaml: allow_implicit_invocation is not false, but SKILL.md sets disable-model-invocation: true"
}

t_flags_only_codex_locked() {
  # Given: the Codex file locks the skill, and SKILL.md does not
  # When
  invocation '' "$(printf 'policy:\n  allow_implicit_invocation: false')"
  # Then
  reports "skills/demo/agents/openai.yaml: allow_implicit_invocation is false, but SKILL.md does not set disable-model-invocation: true"
}

# agent_md <frontmatter lines>: header's repo with a good SKILL.md, and
# skills/demo/agents/helper.md of `---`, these lines, `---`, committed; then
# run check.sh.
agent_md() {
  repo; skill demo
  mkdir -p skills/demo/agents; printf -- '---\n%s\n---\n' "$1" > skills/demo/agents/helper.md
  check_all
}

t_flags_agent_no_frontmatter() {
  # Given: an agent file with no frontmatter
  agent_md x; printf '# helper\n' > skills/demo/agents/helper.md; git add -A; git commit -qm bare
  # When
  run bash scripts/check.sh
  # Then
  reports "skills/demo/agents/helper.md:1: missing frontmatter"
}

t_flags_agent_name_not_file() {
  agent_md "${full_agent/name: helper/name: other}"
  reports "skills/demo/agents/helper.md:2: name does not match file: other"
}

t_flags_agent_empty_description() {
  agent_md "${full_agent/Reviews one \"demo\" diff./\"\"}"
  reports "skills/demo/agents/helper.md:3: empty description"
}

t_flags_agent_block_name() {
  # Given: every field, with the name as a block
  # When
  agent_md "${full_agent/name: helper/name: |-
  helper}"
  # Then
  reports "skills/demo/agents/helper.md:2: name on more than one line"
}

t_flags_shared_agent_no_tier() {
  # Given: a good skill, and the shared explorer with every field but the tier line
  repo; skill demo
  mkdir -p agents
  printf -- '---\n%s\n---\n' "$(printf '%s\n' "${full_agent/name: helper/name: explorer}" | grep -v '^tier: 1$')" > agents/explorer.md
  # When
  check_all
  # Then
  reports "agents/explorer.md:6: no tier line"
}

t_flags_agent_no_tier() {
  # Given: every field but the tier line
  # When
  agent_md "$(printf '%s\n' "$full_agent" | grep -v '^tier: 1$')"
  # Then
  reports "skills/demo/agents/helper.md:6: no tier line"
}

t_flags_agent_no_checker() {
  # Given: every field but the checker line
  # When
  agent_md "$(printf '%s\n' "$full_agent" | grep -v '^checker: no$')"
  # Then
  reports "skills/demo/agents/helper.md:6: no checker line"
}

t_flags_unknown_tier() {
  # Given: every field, with a tier the tier file has no row for
  # When
  agent_md "${full_agent/tier: 1/tier: 5}"
  # Then
  reports "skills/demo/agents/helper.md:5: unknown tier: 5"
}

# tier_line <key> [<row>]: tier_row, then commit and run check.sh.
tier_line() { tier_row "$@"; check_all; }

t_flags_tier_row_bad_format() {
  # Given: a good agent, and a tier-models row cut to three cells
  agent_md "$full_agent"
  # When
  tier_line 2 '2\tclaude-sonnet-5-5 high\tgpt-6.1-terra high'
  # Then
  reports "core/subagents/model-tiers.md:8: row has 3 cells, its header has 4"
}

t_flags_try_cell_no_model_at_tier() {
  # Given: a good agent, and a tier-1 Claude try cell that names Antigravity, which has no tier-1 model
  agent_md "$full_agent"
  # When
  tier_line '1 no' '1 no\tantigravity, claude\tcodex\tclaude'
  # Then
  reports "core/subagents/model-tiers.md:15: 1 no for claude: antigravity has no model at tier 1"
}

t_flags_claude_try_list_ending_elsewhere() {
  # Given: a good agent, and a Claude try cell whose last try is Antigravity
  agent_md "$full_agent"
  # When
  tier_line '2 no' '2 no\tclaude, antigravity\tcodex\tantigravity'
  # Then
  reports "core/subagents/model-tiers.md:17: 2 no for claude: the last try is antigravity, not claude"
}

t_flags_try_order_row_odd_key() {
  # Given: a good agent, and a try-order key with two spaces
  agent_md "$full_agent"
  # When
  tier_line '2 no' '2  no\tclaude\tcodex\tantigravity'
  # Then
  reports "core/subagents/model-tiers.md:17: row 2  no is not <tier> <yes|no>"
}

t_flags_missing_try_order_row() {
  # Given: a good agent, and the try-order row 2 no taken out
  agent_md "$full_agent"
  # When
  tier_line '2 no'
  # Then
  reports "core/subagents/model-tiers.md:14: no try order row 2 no"
}

t_flags_null_description() {
  header "$(printf 'name: demo\ndescription: null')"
  flagged "skills/demo/SKILL.md: empty description"
}

t_flags_comment_description() {
  header "$(printf 'name: demo\ndescription: # add later')"
  flagged "skills/demo/SKILL.md: empty description"
}

t_flags_escaped_quote_name() {
  header "$(printf "name: 'demo''-other'\ndescription: A demo skill.")"
  flagged "skills/demo/SKILL.md: name does not match folder: demo'-other"
}

# times <n> <text>: <text> written <n> times, with no newline.
times() { local i; for ((i = 0; i < $1; i++)); do printf '%s' "$2"; done; }

# body <n>: repo with skills/demo, its README headings, and a SKILL.md whose
# body under the frontmatter is <n> lines of `x`, committed; then run check.sh.
body() {
  repo; skill demo
  printf -- '---\nname: demo\ndescription: A demo skill.\n---\n' > skills/demo/SKILL.md
  for ((i = 0; i < $1; i++)); do printf 'x\n'; done >> skills/demo/SKILL.md
  check_all
}

t_flags_long_body() {
  # Given: a body of 500 lines. When: check.sh
  body 500
  # Then
  flagged "skills/demo/SKILL.md: body too long: 500 lines (limit: under 500)"
}

t_flags_long_description() {
  # Given: a quoted description of 1025 characters. When: check.sh
  header "name: demo
description: \"$(times 1025 a)\""
  # Then
  flagged "skills/demo/SKILL.md: description too long: 1025 characters (limit: 1024)"
}

t_counts_block_nested_indent() {
  # Given: a block description of 510, then 512 indented two more, so YAML
  # keeps those two spaces: 510 + 1 newline + 2 + 512 = 1025. When: check.sh
  header "name: demo
description: |
  $(times 510 a)
    $(times 512 a)"
  # Then
  flagged "skills/demo/SKILL.md: description too long: 1025 characters (limit: 1024)"
}

# agents_md <n>: repo with skills/demo, its README headings, and an AGENTS.md
# of <n> lines of `x`, committed; then run check.sh.
agents_md() {
  repo; skill demo
  for ((i = 0; i < $1; i++)); do printf 'x\n'; done > AGENTS.md
  check_all
}

t_flags_long_agents_md() {
  # Given: an AGENTS.md of 200 lines. When: check.sh
  agents_md 200
  # Then
  flagged "AGENTS.md: too long: 200 lines (limit: under 200)"
}

t_flags_long_agent_file() {
  # Given: a clean repo with a core file of 30,001 characters, each 2 bytes
  repo; skill demo
  times 30001 é > core/guide.md; git add -f core/guide.md
  # When
  check_all
  # Then
  eq exit 1 "$code"; has file "core/guide.md" "$err"; has count 30001 "$err"; has limit 30000 "$err"
}

# hook_file <line>...: hooks/demo.sh with `#!/usr/bin/env bash`, the lines,
# and `exit 0`, run bit set, committed.
hook_file() {
  mkdir -p hooks
  { printf '#!/usr/bin/env bash\n'; printf '%s\n' "$@"; printf 'exit 0\n'; } > hooks/demo.sh
  chmod 755 hooks/demo.sh; git add -A; git commit -qm hook
}

t_flags_hook_without_hook_line() {
  # Given: a hook whose top block has no hook line
  repo; hook_file
  # When
  run bash scripts/check.sh
  # Then
  flagged "hooks/demo.sh:1: no hook line"
}

t_flags_hook_unknown_harness() {
  # Given: a hook line with a harness that is not one of the three
  repo; hook_file '# hook: cursor PreToolUse'
  # When
  run bash scripts/check.sh
  # Then
  flagged "hooks/demo.sh:2: unknown harness cursor"
}

t_flags_hook_unknown_event() {
  # Given: a claude hook line with an event Claude Code does not have
  repo; hook_file '# hook: claude PreTool'
  # When
  run bash scripts/check.sh
  # Then
  flagged "hooks/demo.sh:2: unknown event PreTool for claude"
}

t_flags_shebang_not_executable() {
  # Given: a file that starts with #! and has no run bit, committed
  repo; skill demo
  printf '#!/bin/sh\n' > run.sh; chmod 644 run.sh
  # When
  check_all
  # Then
  flagged "run.sh: starts with #! but is not executable"
}

t_flags_long_name() {
  # Given: a skill whose folder and name are 65 characters
  local n; n="$(times 65 a)"
  repo; skill "$n"
  # When
  check_all
  # Then
  flagged "skills/$n/SKILL.md: name too long: 65 characters (limit: 64)"
}

# readme_msg <skill>: the line the commit-msg hook prints for a skill
# changed without its README.
readme_msg() { printf '%s: changed without its README; add "Readme: unchanged" to the message to skip' "$1"; }

# asks_readme: a commit of the index is stopped, asking for skills/demo's
# README.
asks_readme() { run git commit -m test; stopped "$(readme_msg skills/demo)" 2; }

t_readme_hook_stops_skill_change() {
  hooked; skill demo; git add -A; git commit -qm skill
  printf 'more\n' >> skills/demo/SKILL.md; git add skills
  asks_readme
}

t_marked_change_runs_leak_check() {
  hooked; skill demo; git add -A; git commit -qm skill
  printf 'see %s/x\n' "$mac_home" >> skills/demo/SKILL.md; git add skills
  run git commit -m test -m 'Readme: unchanged'
  stopped "skills/demo/SKILL.md:6: home path: $mac_home" 2
}

# subject_msg <n>: the line the commit-msg hook prints for an <n>-character subject.
subject_msg() { printf 'commit subject too long: %s characters (limit: 50)' "$1"; }

t_subject_hook_stops_long_subject() {
  # Given
  hooked; printf 'x\n' > a.md; git add a.md
  # When
  run git commit -m "$(times 51 a)"
  # Then
  stopped "$(subject_msg 51)"
}

# core: a core with one top-level file.
core() { printf 'hi\n' > core/x.md; git add -f core/x.md; }

# bare_core_skill <text>: a hooked repo with core, core/y.md holding <text>,
# and skill demo reading y.md, committed.
bare_core_skill() {
  hooked; core; printf '%s\n' "$1" > core/y.md; skill demo 'read `../../core/y.md`'
  git add -f core/y.md; git add -A; git commit -qm skill
}

t_readme_hook_asks_named_core() {
  hooked; core; skill demo 'read `../../core/x.md`'; git add -A; git commit -qm skill
  printf 'more\n' >> core/x.md; git add -A
  asks_readme
}

t_readme_hook_asks_core_named_bare() {
  # Given: skill demo reads core/y.md, which names its sibling x.md bare
  bare_core_skill 'see x.md'
  # When
  printf 'more\n' >> core/x.md; git add -A
  # When it is committed, Then
  asks_readme
}

t_readme_hook_asks_core_named_bare_at_end() {
  # Given: as above, with the bare name at the end of a sentence
  bare_core_skill 'see x.md.'
  # When
  printf 'more\n' >> core/x.md; git add -A
  # When it is committed, Then
  asks_readme
}

t_readme_hook_asks_core_named_bare_deleted() {
  # Given: skill demo reads core/y.md, which names its sibling x.md bare
  bare_core_skill 'see x.md'
  # When: the commit deletes x.md
  git rm -q core/x.md
  # When it is committed, Then
  asks_readme
}

t_readme_hook_asks_core_named_bare_staged_only() {
  # Given: skill demo reads core/y.md, which names new.md bare; HEAD has
  # no core/new.md
  bare_core_skill 'see new.md'
  # When: the commit adds new.md, and its working copy is removed
  printf 'hi\n' > core/new.md; git add -f core/new.md; rm core/new.md
  # When it is committed, Then
  asks_readme
}

cases=(
  "flags a home path|t_flags_home_path"
  "flags a linux home path|t_flags_linux_home_path"
  "passes a clean file|t_passes_clean_file"
  "flags an email|t_flags_email"
  "hook stops a commit that adds a private word|t_hook_stops_private_word"
  "hook stops a commit that adds a home path|t_hook_stops_home_path"
  "hook stops a commit that adds a test in a skill folder|t_hook_stops_test_in_skill_folder"
  "hook stops a commit that adds a test in core|t_hook_stops_test_in_core"
  "hook stops a commit that adds a test in agents|t_hook_stops_test_in_agents"
  "hook stops a commit that adds a test in hooks|t_hook_stops_test_in_hooks"
  "flags a private word in an added path|t_flags_private_word_in_path"
  "tree mode scans every tracked file|t_tree_scans_tracked_files"
  "scans a path given from a subfolder|t_scans_path_from_subfolder"
  "flags a missing path in a skill|t_flags_missing_own_path"
  "flags a missing path to another skill|t_flags_missing_skill_path"
  "hook stops a commit that adds a missing path|t_hook_stops_missing_path"
  "flags a harness branch in a skill file|t_flags_harness_branch_in_skill"
  "flags a harness branch in a core file|t_flags_harness_branch_in_core"
  "hook stops a commit that adds a harness branch|t_hook_stops_harness_branch"
  "flags a Skill tool name in a skill file|t_flags_skill_tool_in_skill"
  "flags a listed copy with no license|t_flags_copy_without_license"
  "flags a core row with no owner license|t_flags_core_row_without_license"
  "hook stops a notices row with no license|t_hook_stops_row_without_license"
  "check flags a missing shared rules file|t_flags_missing_shared_rules"
  "check flags an empty shared rules file|t_flags_empty_shared_rules"
  "flags a skill with no README|t_flags_skill_without_readme"
  "flags a README with a missing heading|t_flags_missing_heading"
  "flags a listed skill with no Credits|t_flags_listed_without_credits"
  "flags a skill with a listed file and no Credits|t_flags_listed_file_without_credits"
  "flags a SKILL.md with no frontmatter|t_flags_no_frontmatter"
  "flags a SKILL.md name that is not its folder|t_flags_name_not_folder"
  "flags a SKILL.md with an empty description|t_flags_empty_description"
  "flags a locked skill with no Codex file|t_flags_locked_without_codex_file"
  "flags a locked skill that Codex lets start|t_flags_locked_codex_free"
  "flags a skill only Codex locks|t_flags_only_codex_locked"
  "readme hook stops a skill change without its README|t_readme_hook_stops_skill_change"
  "Readme: unchanged still runs the leak check|t_marked_change_runs_leak_check"
  "commit hook stops a 51-character subject|t_subject_hook_stops_long_subject"
  "readme hook asks a skill that names a changed core file|t_readme_hook_asks_named_core"
  "readme hook asks a skill whose core file names the changed file bare|t_readme_hook_asks_core_named_bare"
  "readme hook follows a bare core name that ends a sentence|t_readme_hook_asks_core_named_bare_at_end"
  "readme hook asks a skill whose bare-named core file the commit deletes|t_readme_hook_asks_core_named_bare_deleted"
  "readme hook follows a bare core name the work tree lacks but the commit holds|t_readme_hook_asks_core_named_bare_staged_only"
  "flags a null description|t_flags_null_description"
  "flags a description that is only a comment|t_flags_comment_description"
  "flags a SKILL.md name with an escaped quote|t_flags_escaped_quote_name"
  "flags a SKILL.md body of 500 lines|t_flags_long_body"
  "flags a description over 1024 characters|t_flags_long_description"
  "counts the nested indent of a block description|t_counts_block_nested_indent"
  "flags a name over 64 characters|t_flags_long_name"
  "flags an AGENTS.md of 200 lines|t_flags_long_agents_md"
  "flags an agent file over 30,000 characters|t_flags_long_agent_file"
  "flags a hook with no hook line|t_flags_hook_without_hook_line"
  "flags a hook line with an unknown harness|t_flags_hook_unknown_harness"
  "flags a hook line with an unknown event|t_flags_hook_unknown_event"
  "flags a #! file with no run bit|t_flags_shebang_not_executable"
  "flags an agent file with no frontmatter|t_flags_agent_no_frontmatter"
  "flags an agent name that is not its file name|t_flags_agent_name_not_file"
  "flags an agent file with an empty description|t_flags_agent_empty_description"
  "flags an agent file with a block name|t_flags_agent_block_name"
  "flags an agent file with no tier line|t_flags_agent_no_tier"
  "flags an agent file with no checker line|t_flags_agent_no_checker"
  "flags an unknown tier|t_flags_unknown_tier"
  "flags a tier row in a bad format|t_flags_tier_row_bad_format"
  "flags a try cell with no model at its tier|t_flags_try_cell_no_model_at_tier"
  "flags a Claude try list that ends on another company|t_flags_claude_try_list_ending_elsewhere"
  "flags a try-order row whose key has two spaces|t_flags_try_order_row_odd_key"
  "flags a missing try-order row|t_flags_missing_try_order_row"
  "flags a shared agent with no tier line|t_flags_shared_agent_no_tier"
)
