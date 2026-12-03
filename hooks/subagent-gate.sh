#!/usr/bin/env bash
# hook: claude PreToolUse Agent|Task|Edit|Write|MultiEdit|NotebookEdit|mcp__t3-code__delegate_task
# hook: codex PreToolUse spawn_agent|Agent|apply_patch|Edit|Write
# hook: antigravity PreToolUse write.*|.*edit.*|.*replace.*|apply_patch|invoke_subagent|.*delegate_task
# subagent-gate.sh: the subagent gate. Claude Code, Codex, and Antigravity run
# it before a tool call, with the call's hook payload on stdin.
#
#   subagent-gate.sh <claude|codex|antigravity> < payload
#
# The rules, read from the agent files through core/subagents/agents.sh tools, so
# no second list of agent names exists here:
#   - The main agent is blocked once per chat and helper in T3, when the
#     helper's first try is not its harness.
#   - A subagent with an agent file here may start another only when that
#     file lists the Agent tool, and only a shared agent, one in agents/.
#     Neither of those lists Agent, so nesting stops at two levels. A
#     subagent with no file here, the plain subagent too, is not checked.
#   - A subagent whose agent file lists neither Edit nor Write may not use a
#     file edit tool. An agent with no file here is not checked.
#   - A chat that T3's record marks as a subagent, whose task starts with
#     `Agent: <name>`, is that agent, looked up once per chat.
#
# Prints one deny line in the harness's own shape, or nothing to allow, and
# exits 0. The hook lines above name every tool the gate reads, for
# scripts/link.sh; they match tool_kind in lib/harness.sh. A bad argument:
# the usage line on stderr, exit 64.
#
# No set -e: a payload jq cannot read prints nothing and lets the call
# through, as the old gate did, so a broken gate never stops the main work.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
repo="$(dirname "$here")"
. "$here/../core/die.sh"
usage='usage: subagent-gate.sh <claude|codex|antigravity>'

harness="${1:-}"
case "$harness" in
  claude|codex|antigravity) ;;
  *) die_usage "$usage" ;;
esac
[ $# -eq 1 ] || die_usage "$usage"

. "$here/lib/harness.sh"
read_input

# The caller is empty for the main agent.
caller=""
[ -z "$(field .agent_id)" ] || caller="$(field .agent_type)"
action="$(tool_kind)"
target=""
case "$action" in
  start_name) target="$(start_name_target)" ;;
  # Why the first line: see docs/adr/0061-the-gate-reads-a-t3-helpers-name-from-its-first-line.md
  start_t3) target="$(tool_arg task | head -1 | sed -nE 's/^Agent: ([A-Za-z0-9_-]+)$/\1/p')" ;;
esac
session="$(field .session_id)"
log="$(transcript_path)"

in_list() { case " $2 " in *" $1 "*) return 0 ;; esac; return 1; }

# agent_file <name>: the agent's file in this repo, or nothing.
agent_file() {
  [[ "$1" =~ ^[A-Za-z0-9_-]+$ ]] || return 0
  local f
  for f in "$repo/agents/$1.md" "$repo"/skills/*/agents/"$1".md; do
    [ -f "$f" ] && { printf '%s\n' "$f"; return 0; }
  done
}
tools_of() { bash "$repo/core/subagents/agents.sh" tools < "$1" 2>/dev/null; }

deny() {
  deny_tool "$1"
  exit 0
}

# in_t3: whether this chat runs in T3. T3 gives Claude Code its thread id, but starts Codex through one shared app server without it,
# so a Codex chat is read from its log, whose first line names the app that
# opened it.
in_t3() {
  [ -n "${T3CODE_THREAD_ID:-}" ] && return 0
  # T3 starts Codex with no thread id, so the log's first originator names T3, see docs/adr/0065-workarounds-for-outside-tools-stay-until-fixed-or-broken.md
  [ "$harness" = codex ] && [ -f "$log" ] && \
    [ "$(head -1 "$log" | jq -r '.payload.originator // ""' 2>/dev/null)" = "T3 Code" ]
}

# t3_helper: the agent this chat is, when T3 started it as a subagent whose
# task starts with `Agent: <name>`, else nothing. T3 runs such a helper as a
# chat of its own, so no agent_id marks it. The answer is kept per chat, a
# failed or slow lookup too, so a chat waits for T3 at most once.
t3_helper() {
  local id="${T3CODE_THREAD_ID:-}" base dir file t3 rec name="" tmp
  [[ "$id" =~ ^[A-Za-z0-9_.:%-]+$ ]] || return 0
  base="${TMPDIR:-/tmp}/subagent-gate-$(id -u)"
  dir="$base/t3"
  file="$dir/$id"
  # In a /tmp that all accounts share, another account could make these
  # folders first and plant an empty answer, so only our own are used.
  owned() { [ -O "$base" ] && [ -O "$dir" ]; }
  owned && [ -f "$file" ] && { cat "$file"; return 0; }
  # With no --messages, t3 prints only the latest 10, and the task drops off.
  # The real t3 is a shell script whose child holds stdout open, so the 2 s
  # limit kills the whole process group, not t3 alone.
  if t3="$(bash "$repo/core/subagents/t3-cli.sh" 2>/dev/null)" \
     && rec="$(python3 -c 'import os, signal, subprocess, sys
p = subprocess.Popen(sys.argv[1:], start_new_session=True)
try:
    sys.exit(p.wait(timeout=2))
except subprocess.TimeoutExpired:
    os.killpg(p.pid, signal.SIGKILL)
    sys.exit(142)' "$t3" thread show "$id" --json --messages 100000 2>/dev/null)"; then
    # A start through T3 that names a role gets T3's role line and a blank
    # line above the task, see docs/adr/0061-the-gate-reads-a-t3-helpers-name-from-its-first-line.md
    name="$(jq -r 'if .thread.relationshipToParent == "subagent" then
        ([.messages[] | select(.role == "user")][0].text // "" | split("\n")
         | if (.[0] | test("^Act as the [a-z]+ sub-agent for this task\\.$")) then .[2:] else . end
         | .[0] // "")
      else "" end' <<<"$rec" 2>/dev/null | sed -nE 's/^Agent: ([A-Za-z0-9_-]+)$/\1/p')"
  fi
  mkdir -p "$dir" 2>/dev/null && owned \
    && tmp="$(mktemp "$dir/.answer.XXXXXX" 2>/dev/null)" \
    && printf '%s\n' "$name" > "$tmp" && mv "$tmp" "$file"
  printf '%s\n' "$name"
}

if [ -z "$caller" ] && [ "$action" != other ] && [ -n "${T3CODE_THREAD_ID:-}" ]; then
  caller="$(t3_helper)"
fi

if [ -z "$caller" ]; then
  [ "$action" = start_name ] && in_t3 || exit 0
  f="$(agent_file "$target")"
  [ -n "$f" ] || exit 0
  home="$(bash "$repo/core/subagents/agents.sh" start "$harness" < "$f" 2>/dev/null)"
  case "$home" in "t3 "*) ;; *) exit 0 ;; esac
  # One mkdir is both the check and the note, so of two starts at once only
  # one is refused. The user id keeps another account's folder in a shared
  # /tmp from blocking the note.
  [[ "$session" =~ ^[A-Za-z0-9_-]+$ ]] || exit 0
  notes="${TMPDIR:-/tmp}/subagent-gate-$(id -u)/$session"
  mkdir -p "$notes" 2>/dev/null && mkdir "$notes/$target" 2>/dev/null || exit 0
  deny "Blocked by the subagent gate: in T3, start $target on its first try, ${home#t3 }, through T3's delegate_task, per core/subagents/facts.md § Skill agents. When no try can run, start it by name again: it then runs on its last try."
fi

if [ "$action" = start_name ] || [ "$action" = start_t3 ]; then
  f="$(agent_file "$caller")"
  [ -n "$f" ] || exit 0
  if in_list Agent "$(tools_of "$f")" \
     && [[ "$target" =~ ^[A-Za-z0-9_-]+$ ]] && [ -f "$repo/agents/$target.md" ]; then
    exit 0
  fi
  deny "Blocked by the subagent gate: $caller may not start $target. Only an agent whose file lists the Agent tool may start a subagent, and only the explorer or the runner, so nesting stops at two levels."
fi
if [ "$action" = edit ]; then
  f="$(agent_file "$caller")"
  [ -n "$f" ] || exit 0
  t="$(tools_of "$f")"
  in_list Edit "$t" || in_list Write "$t" || \
    deny "Blocked by the subagent gate: $caller may not use a file edit tool, since its agent file lists no Edit or Write tool."
fi
exit 0
