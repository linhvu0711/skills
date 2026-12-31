# Shared helpers for the hooks in this folder. Each gate takes the harness as $1
# (claude, codex, or antigravity), sources this file, and calls read_input.
# The harnesses differ in hook input, tool names, where a session's own log
# lives, how a Codex chat shows that T3 opened it, and answer shape.
# FAIL OPEN: a helper that cannot parse returns empty or false. Never use set -e,
# see docs/adr/0066-hooks-fail-open.md

HARNESS=${1:-claude}
INPUT=""

read_input() { INPUT=$(cat) || INPUT=""; }

field() { jq -r "$1 // empty" <<<"$INPUT" 2>/dev/null; }

# caller_id: the id of the subagent that makes this call, empty for the main
# agent.
caller_id() {
  case $HARNESS in
    # Antigravity's payload marks no subagent; T3 helpers are found by t3_helper.
    antigravity) ;;
    *) field .agent_id ;;
  esac
}

# caller_agent: the agent type of the subagent that makes this call, empty for
# the main agent.
caller_agent() { [ -n "$(caller_id)" ] && field .agent_type; }

# session_id: this chat's id.
session_id() {
  case $HARNESS in
    antigravity) field .conversationId ;;
    *) field .session_id ;;
  esac
}

# session_log: this session's own log when the file exists, else nothing. A
# Claude subagent's payload names its parent's log, and a subagent does not
# see its parent's context, so it reads its own log, kept beside that one.
session_log() {
  local log agent session sub
  case $HARNESS in
    antigravity) log=$(field .transcriptPath) ;;
    *) log=$(field .transcript_path) ;;
  esac
  agent=$(caller_id); session=$(session_id)
  if [ "$HARNESS" = claude ] && [ -n "$agent" ] && [ -n "$session" ]; then
    sub="$(dirname "$log")/$session/subagents/agent-$agent.jsonl"
    [ -f "$sub" ] && log=$sub
  fi
  [ -f "$log" ] && printf '%s\n' "$log"
}

# in_t3: whether this chat runs in T3. T3 gives Claude Code its thread id, but starts Codex through one shared app server without it,
# so a Codex chat is read from its log, whose first line names the app that
# opened it.
in_t3() {
  local log
  [ -n "${T3CODE_THREAD_ID:-}" ] && return 0
  [ "$HARNESS" = codex ] || return 1
  log=$(session_log)
  # T3 starts Codex with no thread id, so the log's first originator names T3, see docs/adr/0065-workarounds-for-outside-tools-stay-until-fixed-or-broken.md
  [ -n "$log" ] && \
    [ "$(head -1 "$log" | jq -r '.payload.originator // ""' 2>/dev/null)" = "T3 Code" ]
}

# The user's prompt this turn, or empty when this event is not the turn's start.
turn_prompt() {
  case $HARNESS in
    antigravity) [[ $(field .invocationNum) == 0 ]] && field .lastUserInput ;;
    *) field .prompt ;;
  esac
}

# tool_name: the name of the tool this call runs.
tool_name() {
  case $HARNESS in
    antigravity) field .toolCall.name ;;
    *) field .tool_name ;;
  esac
}

# shell_command: the command line of a shell tool call, else empty.
shell_command() {
  case $HARNESS in
    antigravity) [[ $(tool_name) == run_command ]] && field .toolCall.args.CommandLine ;;
    codex) field 'select(.tool_name != "apply_patch") | .tool_input | (.command // .cmd)
             | if type == "array" then join(" ") else . end' | grep -v '^\*\*\* Begin Patch' ;;
    *) field .tool_input.command ;;
  esac
}

# tool_kind: what this tool call does: edit (a file edit tool), start_name (a
# start of a subagent by name), start_t3 (a start through T3's delegate_task,
# which each harness lists under a name of its own that ends so), or other.
tool_kind() {
  local t; t=$(tool_name)
  case "$HARNESS:$t" in
    *delegate_task) echo start_t3 ;;
    antigravity:invoke_subagent) echo start_name ;;
    antigravity:*) if grep -qiE 'write|edit|replace|patch' <<<"$t"; then echo edit; else echo other; fi ;;
    codex:apply_patch|codex:Edit|codex:Write) echo edit ;;
    codex:spawn_agent|codex:Agent) echo start_name ;;
    claude:Edit|claude:Write|claude:MultiEdit|claude:NotebookEdit) echo edit ;;
    claude:Agent|claude:Task) echo start_name ;;
    *) echo other ;;
  esac
}

# start_name_target: the agent a start by name names, else the harness's
# plain subagent.
start_name_target() {
  case $HARNESS in
    # Antigravity has no agent files, so its start names no agent.
    antigravity) ;;
    codex) jq -r '.tool_input.agent_type // "default"' <<<"$INPUT" 2>/dev/null ;;
    *) jq -r '.tool_input.subagent_type // "general-purpose"' <<<"$INPUT" 2>/dev/null ;;
  esac
}

# tool_arg <key>: one input of this tool call.
tool_arg() {
  case $HARNESS in
    antigravity) jq -r --arg k "$1" '.toolCall.args[$k] // empty' <<<"$INPUT" 2>/dev/null ;;
    *) jq -r --arg k "$1" '.tool_input[$k] // empty' <<<"$INPUT" 2>/dev/null ;;
  esac
}

# patch_paths: each file an apply_patch text adds or changes, read from stdin.
patch_paths() { sed -nE 's/^\*\*\* (Add|Update) File: (.*)$/\2/p'; }

# redirect_paths: each file a shell command text on stdin writes with >, >>, or
# tee. Codex and Antigravity often write files from the shell, not a file tool.
# A quoted target is read whole, so its path may hold a space.
redirect_paths() {
  grep -oE '(>>?|tee( -a)?)[[:space:]]*("[^"]*"|'"'"'[^'"'"']*'"'"'|[^[:space:]"'"'"'|;&<>()]+)' \
    | sed -E 's/^(>>?|tee( -a)?)[[:space:]]*//; s/^"(.*)"$/\1/; s/^'"'"'(.*)'"'"'$/\1/' | grep -v '^/dev/'
}

# antigravity_path: the jq that reads the file from an Antigravity file tool's
# arguments, whose name for it differs by tool.
antigravity_path='(.Path // .TargetFile // .AbsolutePath // .FilePath // .file_path)'

# absolute <cwd>: each path on stdin that is not empty, made absolute against
# the cwd when there is one.
absolute() {
  local p
  while IFS= read -r p; do
    [[ -z "$p" ]] && continue
    [[ "$p" == /* || -z "$1" ]] && printf '%s\n' "$p" || printf '%s\n' "$1/$p"
  done
}

# written_paths: each file this tool call writes, made absolute against the cwd.
written_paths() {
  local cwd; cwd=$(field .cwd)
  case $HARNESS in
    antigravity)
      { shell_command | redirect_paths
        [[ $(tool_kind) == edit ]] || exit 0
        field ".toolCall.args | $antigravity_path"
        field '.toolCall.args | (.Patch // .patch // .Input // .input)' | patch_paths; } ;;
    codex)
      { field .tool_input.file_path
        field '.tool_input | (.command // .patch // .input) | strings' | patch_paths
        shell_command | redirect_paths; } ;;
    *)
      field .tool_input.file_path ;;
  esac | absolute "$cwd"
}

# tool_calls_text <log>: one line per tool call in the session log: its name, a
# tab, and its input as JSON text. Codex wraps calls in an `exec` script, so the
# text still holds the inner calls.
tool_calls_text() {
  case $HARNESS in
    antigravity)
      jq -r 'select(.type? == "PLANNER_RESPONSE") | .tool_calls[]? | "\(.name)\t\(.args | tojson)"' "$1" 2>/dev/null ;;
    codex)
      jq -r 'select(.type? == "response_item") | .payload
        | select(.type? == "function_call" or .type? == "custom_tool_call")
        | "\(.name)\t\((.arguments // .input // "") | tostring | gsub("\n"; "\\n"))"' "$1" 2>/dev/null ;;
    *)
      jq -r 'select(.type? == "assistant") | .message.content[]?
        | select(.type? == "tool_use") | "\(.name)\t\(.input | tojson)"' "$1" 2>/dev/null ;;
  esac
}

# codex_commands <log>: each command and patch the Codex log holds, decoded
# once. A function_call's arguments are JSON text; an exec call's input is
# JavaScript, whose strings, in double quotes, single quotes, or backticks,
# are made JSON strings and decoded. One that does not decode, as one with
# \x41, which JSON lacks, gives nothing.
codex_commands() {
  jq -r 'def js_string: .[1:-1]
      | gsub("(?<e>\\\\.)|(?<q>\")|(?<c>[\u0001-\u001f])";
          if .e then (if .e == "\\\u0027" or .e == "\\`" then .e[1:] else .e end)
          elif .q then "\\\"" else (.c | tojson | .[1:-1]) end)
      | "\"" + . + "\"" | fromjson;
    select(.type? == "response_item") | .payload
    | if .type? == "function_call" then
        .arguments | try fromjson catch empty | objects
        | (.cmd // .command // .input // .patch) | if type == "array" then join(" ") else . end | strings
      elif .type? == "custom_tool_call" and .name? == "exec" then
        .input | strings
        | scan("\"(?:[^\"\\\\]|\\\\.)*\"|\u0027(?:[^\u0027\\\\]|\\\\.)*\u0027|`(?:[^`\\\\]|\\\\.)*`")
        | try js_string catch empty
      elif .type? == "custom_tool_call" then .input | strings
      else empty end' "$1" 2>/dev/null
}

# user_texts <log>: the user's own messages, one JSON string per line.
user_texts() {
  case $HARNESS in
    antigravity) jq -c 'select(.type? == "USER_INPUT") | .content' "$1" 2>/dev/null ;;
    codex) jq -c 'select(.type? == "response_item") | .payload | select(.type? == "message" and .role? == "user") | .content' "$1" 2>/dev/null ;;
    *) jq -c 'select(.type? == "user") | .message.content | select(type == "string")' "$1" 2>/dev/null ;;
  esac
}

# skill_loaded <log> <skill>: true when the session called the skill, typed it
# as a command, or read its SKILL.md.
skill_loaded() {
  local log=$1 s=$2
  [[ -f "$log" ]] && grep -q "$s" "$log" 2>/dev/null || return 1
  case $HARNESS in
    claude)
      tool_calls_text "$log" | grep -qE "^Skill	.*\"skill\":\"$s\"" && return 0
      tool_calls_text "$log" | grep -E '^Read	' | cut -f2- | jq -e --arg s "$s" \
        'select((.file_path // "") | endswith("/" + $s + "/SKILL.md"))' >/dev/null 2>&1 && return 0
      user_texts "$log" | grep -qE "<command-name>/?$s</command-name>" ;;
    *)
      tool_calls_text "$log" | grep -viE '^[^	]*(write|edit|replace|patch)[^	]*	|\*\*\* Begin Patch' \
        | grep -qE "/$s/SKILL\.md" && return 0
      user_texts "$log" | grep -qE "(^\"|\\\\n|[[:space:]])[/\$]$s([[:space:]\"]|\\\\n|$)" ;;
  esac
}

# edited_files <log>: each file the session wrote or edited, once.
edited_files() {
  local log=$1 cwd=""
  [[ $HARNESS == codex ]] && cwd=$(jq -r 'select(.type? == "session_meta") | .payload.cwd // empty' "$log" 2>/dev/null | head -1)
  case $HARNESS in
    antigravity)
      jq -r 'select(.type? == "PLANNER_RESPONSE") | .tool_calls[]?
        | select(.name | test("write|edit|replace"; "i")) | .args
        | '"$antigravity_path"' // empty' "$log" 2>/dev/null
      jq -r 'select(.type? == "PLANNER_RESPONSE") | .tool_calls[]?
        | select(.name == "run_command") | .args.CommandLine // empty' "$log" 2>/dev/null | redirect_paths ;;
    codex)
      codex_commands "$log" | patch_paths
      codex_commands "$log" | redirect_paths ;;
    *)
      tool_calls_text "$log" | grep -E '^(Write|Edit|MultiEdit)	' | cut -f2- | jq -r '.file_path // empty' 2>/dev/null ;;
  esac | absolute "$cwd" | awk '!seen[$0]++'
}

# prose_files <log>: edited files people read (a README, a .md under docs/)
# that still exist. Temp folders are scratch, never shipped.
prose_files() {
  local p name
  while IFS= read -r p; do
    case "$p" in /tmp/*|/private/*|/var/folders/*) continue ;; esac
    name=$(basename "$p" | tr '[:upper:]' '[:lower:]')
    case "$name" in readme*.md) ;; *.md) [[ "$p" == */docs/* ]] || continue ;; *) continue ;; esac
    [[ -f "$p" ]] && printf '%s\n' "$p"
  done < <(edited_files "$1")
}

# unslopped_prose: the prose files this session edited, on one line, while it
# has not loaded the unslop skill; nothing once it has, or with no log.
unslopped_prose() {
  local log
  log=$(session_log)
  [ -n "$log" ] || return 0
  skill_loaded "$log" unslop && return 0
  prose_files "$log" | paste -sd " " -
}

# deny_tool <reason>: stop this tool call and tell the agent why.
deny_tool() {
  case $HARNESS in
    antigravity) jq -cn --arg r "$1" '{decision: "deny", reason: $r}' ;;
    *) jq -cn --arg r "$1" '{hookSpecificOutput: {hookEventName: "PreToolUse",
         permissionDecision: "deny", permissionDecisionReason: $r}}' ;;
  esac 2>/dev/null
}

# stop_is_repeat: true when this stop already follows a gate's "go on", so a
# gate asks at most once per reply.
stop_is_repeat() {
  case $HARNESS in
    antigravity) [[ $(field .continuationActive) == true ]] ;;
    *) [[ $(field .stop_hook_active) == true ]] ;;
  esac
}

# block_stop <reason>: keep the agent going with this instruction.
block_stop() {
  case $HARNESS in
    antigravity) jq -n --arg r "$1" '{decision: "continue", reason: $r}' ;;
    *) jq -n --arg r "$1" '{decision: "block", reason: $r}' ;;
  esac 2>/dev/null
}

# add_context <text>: add the text to the model's context before it answers.
add_context() {
  case $HARNESS in
    antigravity) jq -n --arg t "$1" '{injectSteps: [{systemMessage: {systemMessage: $t}}]}' 2>/dev/null ;;
    codex) jq -n --arg t "$1" --arg e "$(field .hook_event_name)" \
             '{hookSpecificOutput: {hookEventName: ($e | if . == "" then "UserPromptSubmit" else . end), additionalContext: $t}}' 2>/dev/null ;;
    *) printf '%s\n' "$1" ;;
  esac
}
