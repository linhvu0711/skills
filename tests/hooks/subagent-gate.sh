# subagent-gate.sh: the cases for hooks/subagent-gate.sh, fed
# one hook payload at a time. tests/run.sh sources this file after lib.sh and
# runs its cases. The gate reads this checkout's real agent files and the test
# tier file, so a case proves the rules as they ship and a model swap needs no
# test edit.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

# gate <harness> <payload>: run the gate for that harness on the payload,
# outside T3, in a fresh temp folder T that is also its TMPDIR. The test run
# itself may sit in a T3 chat, so T3CODE_THREAD_ID is unset.
gate() {
  T="$(cd "$(mktemp -d)" && pwd -P)"; harness="$1"
  printf '%s' "$2" > "$T/payload.json"
  run env -u T3CODE_THREAD_ID TMPDIR="$T" MODEL_TIERS="$here/../fixtures/model-tiers.md" bash "$here/../../hooks/subagent-gate.sh" "$1" < "$T/payload.json"
}

# fake_t3 <relationship> <first message> [exit code] [seconds]: write, in a
# fresh folder F3, the t3 that t3_gate runs. It adds a line to F3/t3.calls,
# sleeps that long in a child, prints a thread record whose relationship is
# <relationship> (empty for a main chat) and whose first message is
# <first message>, and exits with that code.
fake_t3() {
  F3="$(cd "$(mktemp -d)" && pwd -P)"
  jq -cn --arg r "$1" --arg t "$2" \
    '{thread: {relationshipToParent: (if $r == "" then null else $r end)}, messages: [{role: "user", text: $t}], error: null}' > "$F3/record.json"
  { printf '#!/usr/bin/env bash\n'
    printf 'echo "$*" >> %q\n' "$F3/t3.calls"
    [ -z "${4:-}" ] || printf '/bin/sleep %s\n' "$4"
    printf 'cat %q\n' "$F3/record.json"
    printf 'exit %s\n' "${3:-0}"; } > "$F3/t3"
  chmod +x "$F3/t3"
}

# t3_gate <harness> <payload>: gate, in T3, with the fake t3 of F3, or a main
# chat's when the case wrote none. Its TMPDIR is NOTES when a case sets it, so
# two calls share the gate's notes, else the fresh T.
t3_gate() {
  T="$(cd "$(mktemp -d)" && pwd -P)"; harness="$1"
  printf '%s' "$2" > "$T/payload.json"
  [ -n "${F3:-}" ] || fake_t3 '' x
  run env T3CODE_THREAD_ID=t1 T3CODE_CLI_PATH="$F3/t3" TMPDIR="${NOTES:-$T}" MODEL_TIERS="$here/../fixtures/model-tiers.md" bash "$here/../../hooks/subagent-gate.sh" "$1" < "$T/payload.json"
}

# The first message of a helper that T3 started with a role and the task
# `Agent: explorer`, as T3 writes it.
explorer_task=$'Act as the review sub-agent for this task.\n\nAgent: explorer\nFind the callers.'

# claude_main_start <agent_type>: a Claude Code payload in which the main
# agent starts that agent.
claude_main_start() {
  printf '{"session_id":"s1","hook_event_name":"PreToolUse","tool_name":"Agent","tool_input":{"subagent_type":"%s","prompt":"x"}}' "$1"
}

# claude_start <agent_type>: a Claude Code payload in which that subagent
# starts the explorer; an empty type is the main agent's call.
claude_start() {
  local who=''
  [ -z "$1" ] || who='"agent_id":"a1","agent_type":"'"$1"'",'
  printf '{"session_id":"s1",%s"hook_event_name":"PreToolUse","tool_name":"Agent","tool_input":{"subagent_type":"explorer","prompt":"x"}}' "$who"
}

# claude_edit <agent_type>: a Claude Code payload in which that subagent
# edits a file; an empty type is the main agent's call.
claude_edit() {
  local who=''
  [ -z "$1" ] || who='"agent_id":"a1","agent_type":"'"$1"'",'
  printf '{"session_id":"s1",%s"hook_event_name":"PreToolUse","tool_name":"Edit","tool_input":{"file_path":"/tmp/x","old_string":"a","new_string":"b"}}' "$who"
}

# codex_call <agent_type> <tool_name> <tool_input>: a Codex payload for a call
# by that subagent.
codex_call() {
  printf '{"session_id":"s1","turn_id":"t1","cwd":"/tmp","model":"m","permission_mode":"default","transcript_path":"/tmp/t","tool_use_id":"u1","hook_event_name":"PreToolUse","agent_id":"a1","agent_type":"%s","tool_name":"%s","tool_input":%s}' "$1" "$2" "$3"
}
codex_spawn='{"agent_type":"explorer","message":"x"}'

# denied <name>...: the gate refused the call in the harness's own answer
# shape, and its reason names each of these.
denied() {
  local answer='.hookSpecificOutput | select(.hookEventName == "PreToolUse") | [.permissionDecision, .permissionDecisionReason]' n
  [ "$harness" != antigravity ] || answer='[.decision, .reason]'
  answer="$(jq -r "$answer | @tsv" <<<"$out")"
  eq "exit and decision" "0|deny" "$code|${answer%%$'\t'*}"
  for n in "$@"; do has reason "$n" "$answer"; done
}

# allowed: the gate let the call through with no answer.
allowed() { eq "exit and stdout" "0|" "$code|$out"; }

t_gate_claude_refuses_main_first_t3_logic_reviewer() {
  # Given: T3 is on, and no note exists
  # When
  t3_gate claude "$(claude_main_start logic-reviewer)"
  # Then
  denied logic-reviewer 'antigravity gemini-4-neon medium'
}

t_gate_t3_second_logic_reviewer_start_goes_through() {
  # Given: T3 is on; the logic reviewer's first start in chat s1 was refused
  NOTES="$(mktemp -d)"; t3_gate claude "$(claude_main_start logic-reviewer)"; denied logic-reviewer
  # When
  t3_gate claude "$(claude_main_start logic-reviewer)"
  # Then
  allowed
}

t_gate_t3_refuses_design_checker_after_logic_reviewer() {
  # Given: T3 is on; the logic reviewer's first start in chat s1 was refused
  NOTES="$(mktemp -d)"; t3_gate claude "$(claude_main_start logic-reviewer)"
  # When
  t3_gate claude "$(claude_main_start plan-design-checker)"
  # Then
  denied plan-design-checker 'antigravity gemini-4-neon high'
}

# codex_log_start <originator>: outside T3's env, a Codex main agent starts
# the logic reviewer in a chat whose log was opened by that app.
codex_log_start() {
  local log; log="$(mktemp)"
  printf '{"type":"session_meta","payload":{"id":"s1","originator":"%s"}}\n' "$1" > "$log"
  gate codex '{"session_id":"s1","transcript_path":"'"$log"'","hook_event_name":"PreToolUse","tool_name":"spawn_agent","tool_input":{"agent_type":"logic-reviewer","message":"x"}}'
}

t_gate_codex_refuses_main_in_t3_log() {
  # Given: T3CODE_THREAD_ID unset; the chat log's first line names T3 Code
  # When
  codex_log_start 'T3 Code'
  # Then
  denied logic-reviewer 'claude claude-opus-5-5 high'
}

t_gate_codex_main_outside_t3_log() {
  # Given: the same, with a chat log opened by the Codex CLI
  # When
  codex_log_start codex_cli_rs
  # Then
  allowed
}

t_gate_claude_main_t3_explorer() {
  # Given: T3 is on; the explorer's first try is Claude
  # When
  t3_gate claude "$(claude_main_start explorer)"
  # Then
  allowed
}

t_gate_claude_main_logic_reviewer_outside_t3() {
  # Given: T3CODE_THREAD_ID is unset
  # When
  gate claude "$(claude_main_start logic-reviewer)"
  # Then
  allowed
}

t_gate_t3_unreadable_payload() {
  # Given: T3 is on; a payload that is not JSON
  # When
  t3_gate claude 'not json'
  # Then
  allowed
}

t_gate_t3_agent_without_file() {
  # Given: T3 is on; the main agent starts an agent with no file here
  # When
  t3_gate claude "$(claude_main_start general-purpose)"
  # Then
  allowed
}

t_gate_t3_blocks_explorer_edit() {
  # Given: T3 started the explorer, with a role
  fake_t3 subagent "$explorer_task"
  # When
  t3_gate claude "$(claude_edit '')"
  # Then
  denied explorer
}

t_gate_t3_blocks_explorer_edit_no_role() {
  # Given: T3 started the explorer, with no role
  fake_t3 subagent $'Agent: explorer\nFind the callers.'
  # When
  t3_gate claude "$(claude_edit '')"
  # Then
  denied explorer
}

t_gate_t3_blocks_explorer_start_by_name() {
  # Given: T3 started the explorer
  fake_t3 subagent "$explorer_task"
  # When: it starts the explorer by name
  t3_gate claude "$(claude_start '')"
  # Then
  denied explorer
}

t_gate_t3_no_agent_line() {
  # Given: a T3 helper whose task names an agent only on its second line
  fake_t3 subagent $'Find the callers.\nAgent: explorer'
  # When
  t3_gate claude "$(claude_edit '')"
  # Then
  allowed
}

t_gate_t3_no_agent_file() {
  # Given: a T3 helper whose task names an agent with no file here
  fake_t3 subagent $'Agent: nobody\nFind the callers.'
  # When
  t3_gate claude "$(claude_edit '')"
  # Then
  allowed
}

t_gate_t3_main_chat_edits() {
  # Given: a main chat, not a subagent, whose first message names the explorer
  fake_t3 '' $'Agent: explorer\nFind the callers.'
  # When
  t3_gate claude "$(claude_edit '')"
  # Then
  allowed
}

t_gate_t3_failed_lookup() {
  # Given: the lookup prints the explorer's record, then fails
  fake_t3 subagent "$explorer_task" 1
  # When
  t3_gate claude "$(claude_edit '')"
  # Then
  allowed
}

t_gate_t3_slow_lookup() {
  # Given: the lookup takes 5 s, then prints the explorer's record
  fake_t3 subagent "$explorer_task" 0 5
  # When
  local start=$SECONDS
  t3_gate claude "$(claude_edit '')"
  # Then
  eq "stdout and under 4 s" "|yes" "$out|$([ $((SECONDS - start)) -lt 4 ] && echo yes)"
}

t_gate_t3_blocks_explorer_edit_without_perl() {
  # Given: T3 started the explorer; perl on the path fails
  fake_t3 subagent "$explorer_task"
  local P; P="$(mktemp -d)"
  printf '#!/bin/sh\nexit 127\n' > "$P/perl"; chmod +x "$P/perl"
  local PATH="$P:$PATH"
  # When
  t3_gate claude "$(claude_edit '')"
  # Then
  denied explorer
}

t_gate_t3_looks_up_once() {
  # Given: T3 started the explorer; two calls share one TMPDIR
  fake_t3 subagent "$explorer_task"; NOTES="$(mktemp -d)"
  # When
  t3_gate claude "$(claude_edit '')"; t3_gate claude "$(claude_edit '')"
  # Then
  eq lookups 1 "$(wc -l < "$F3/t3.calls" | tr -d ' ')"
}

# claude_t3_start <task>: a Claude Code payload in which the chat starts a
# helper through T3's start tool with that task.
claude_t3_start() {
  jq -cn --arg t "$1" '{session_id: "s1", hook_event_name: "PreToolUse", tool_name: "mcp__t3-code__delegate_task",
    tool_input: {target: {providerInstanceId: "claudeAgent", model: "claude-haiku-5-5"}, task: $t}}'
}

t_gate_t3_blocks_explorer_start_through_t3() {
  # Given: T3 started the explorer
  fake_t3 subagent "$explorer_task"
  # When: it starts the runner through T3
  t3_gate claude "$(claude_t3_start $'Agent: runner\nRun the tests.')"
  # Then
  denied explorer runner
}

t_gate_t3_checker_starts_explorer_through_t3() {
  # Given: T3 started plan-correctness-checker
  fake_t3 subagent $'Agent: plan-correctness-checker\nCheck the plan.'
  # When: it starts the explorer through T3
  t3_gate claude "$(claude_t3_start $'Agent: explorer\nFind the callers.')"
  # Then
  allowed
}

t_gate_t3_main_starts_through_t3() {
  # Given: a main chat
  # When: it starts plan-correctness-checker through T3
  t3_gate claude "$(claude_t3_start $'Agent: plan-correctness-checker\nCheck the plan.')"
  # Then
  allowed
}

t_gate_t3_blocks_explorer_write_antigravity() {
  # Given: T3 started the explorer in Antigravity
  fake_t3 subagent "$explorer_task"
  # When: it writes a file
  t3_gate antigravity '{"toolCall":{"name":"write_file","args":{"TargetFile":"/tmp/x","CodeContent":"b"}},"transcriptPath":"/tmp/t","cwd":"/tmp"}'
  # Then
  denied explorer
}

t_gate_t3_blocks_explorer_start_through_t3_antigravity() {
  # Given: T3 started the explorer in Antigravity
  fake_t3 subagent "$explorer_task"
  # When: it starts the runner through T3
  t3_gate antigravity "$(jq -cn --arg t $'Agent: runner\nRun the tests.' '{toolCall: {name: "mcp_t3-code_delegate_task",
    args: {target: {providerInstanceId: "claudeAgent", model: "claude-haiku-5-5"}, task: $t}}, transcriptPath: "/tmp/t", cwd: "/tmp"}')"
  # Then
  denied explorer runner
}

t_gate_t3_antigravity_main_starts_helper() {
  # Given: T3 is on, and the chat is a main chat
  # When: the main agent starts a helper
  t3_gate antigravity '{"conversationId":"c1","hookEventName":"PreToolUse","toolCall":{"name":"invoke_subagent","args":{"Prompt":"x"}},"transcriptPath":"/tmp/t","cwd":"/tmp"}'
  # Then
  allowed
}

t_gate_claude_checker_starts_explorer() {
  # Given: plan-correctness-checker starts the explorer
  # When
  gate claude "$(claude_start plan-correctness-checker)"
  # Then
  allowed
}

t_gate_claude_blocks_scope_reviewer_start() {
  # Given: the scope reviewer starts the explorer
  # When
  gate claude "$(claude_start scope-reviewer)"
  # Then
  denied scope-reviewer explorer
}

t_gate_claude_blocks_explorer_start() {
  # Given: the explorer, itself started by a checker, starts the explorer
  # When
  gate claude "$(claude_start explorer)"
  # Then
  denied explorer
}

t_gate_claude_main_starts_any() {
  # Given: the main agent starts the explorer
  # When
  gate claude "$(claude_start '')"
  # Then
  allowed
}

t_gate_claude_blocks_explorer_edit() {
  # Given: the explorer edits a file
  # When
  gate claude "$(claude_edit explorer)"
  # Then
  denied explorer
}

t_gate_claude_main_edits() {
  # Given: the main agent edits a file
  # When
  gate claude "$(claude_edit '')"
  # Then
  allowed
}

t_gate_codex_checker_starts_explorer() {
  # Given: plan-correctness-checker starts the explorer
  # When
  gate codex "$(codex_call plan-correctness-checker spawn_agent "$codex_spawn")"
  # Then
  allowed
}

t_gate_codex_blocks_scope_reviewer_start() {
  # Given: the scope reviewer starts the explorer
  # When
  gate codex "$(codex_call scope-reviewer spawn_agent "$codex_spawn")"
  # Then
  denied scope-reviewer explorer
}

t_gate_codex_blocks_explorer_start() {
  # Given: the explorer, itself started by a checker, starts the explorer
  # When
  gate codex "$(codex_call explorer spawn_agent "$codex_spawn")"
  # Then
  denied explorer
}

t_gate_codex_blocks_explorer_edit() {
  # Given: the explorer adds a file with apply_patch
  # When
  gate codex "$(codex_call explorer apply_patch '{"command":"*** Begin Patch\n*** Add File: x\n+hi\n*** End Patch"}')"
  # Then
  denied explorer
}

t_gate_claude_plain_subagent_starts_helper() {
  # Given: the plain subagent, which has no agent file here, starts the explorer
  # When
  gate claude "$(claude_start general-purpose)"
  # Then
  allowed
}

cases=(
  "gate lets a claude checker start the explorer|t_gate_claude_checker_starts_explorer"
  "gate blocks a claude scope reviewer's start|t_gate_claude_blocks_scope_reviewer_start"
  "gate blocks a claude explorer's start|t_gate_claude_blocks_explorer_start"
  "gate lets a claude plain subagent start a helper|t_gate_claude_plain_subagent_starts_helper"
  "gate lets the claude main agent start any agent|t_gate_claude_main_starts_any"
  "gate blocks a claude explorer's edit|t_gate_claude_blocks_explorer_edit"
  "gate lets the claude main agent edit|t_gate_claude_main_edits"
  "gate lets a codex checker start the explorer|t_gate_codex_checker_starts_explorer"
  "gate blocks a codex scope reviewer's start|t_gate_codex_blocks_scope_reviewer_start"
  "gate blocks a codex explorer's start|t_gate_codex_blocks_explorer_start"
  "gate blocks a codex explorer's edit|t_gate_codex_blocks_explorer_edit"
  "gate refuses a claude main agent's first T3 start of the logic reviewer|t_gate_claude_refuses_main_first_t3_logic_reviewer"
  "gate lets a claude main agent start the explorer in T3|t_gate_claude_main_t3_explorer"
  "gate lets a claude main agent start the logic reviewer outside T3|t_gate_claude_main_logic_reviewer_outside_t3"
  "gate lets an unreadable T3 payload through|t_gate_t3_unreadable_payload"
  "gate lets a T3 start of an agent with no file through|t_gate_t3_agent_without_file"
  "gate lets a second T3 start of the logic reviewer through|t_gate_t3_second_logic_reviewer_start_goes_through"
  "gate refuses the design checker after it refused the logic reviewer|t_gate_t3_refuses_design_checker_after_logic_reviewer"
  "gate refuses a codex main agent's first start of the logic reviewer in a T3 chat log|t_gate_codex_refuses_main_in_t3_log"
  "gate lets a codex main agent start the logic reviewer outside T3|t_gate_codex_main_outside_t3_log"
  "gate blocks a T3 explorer's edit|t_gate_t3_blocks_explorer_edit"
  "gate blocks a T3 explorer's edit with no role line|t_gate_t3_blocks_explorer_edit_no_role"
  "gate blocks a T3 explorer's start by name|t_gate_t3_blocks_explorer_start_by_name"
  "gate lets a T3 chat with no Agent line through|t_gate_t3_no_agent_line"
  "gate lets a T3 chat that names no agent file through|t_gate_t3_no_agent_file"
  "gate lets the main T3 chat edit|t_gate_t3_main_chat_edits"
  "gate lets a call through when the T3 lookup fails|t_gate_t3_failed_lookup"
  "gate lets a call through when the T3 lookup is slow|t_gate_t3_slow_lookup"
  "gate blocks a T3 explorer's edit without perl|t_gate_t3_blocks_explorer_edit_without_perl"
  "gate looks a T3 chat up once|t_gate_t3_looks_up_once"
  "gate blocks a T3 explorer's start through T3|t_gate_t3_blocks_explorer_start_through_t3"
  "gate lets a T3 plan checker start the explorer through T3|t_gate_t3_checker_starts_explorer_through_t3"
  "gate lets the main T3 chat start any helper through T3|t_gate_t3_main_starts_through_t3"
  "gate blocks a T3 explorer's write in Antigravity|t_gate_t3_blocks_explorer_write_antigravity"
  "gate blocks a T3 explorer's start through T3 in Antigravity|t_gate_t3_blocks_explorer_start_through_t3_antigravity"
  "gate lets the antigravity main agent start a helper in T3|t_gate_t3_antigravity_main_starts_helper"
)
