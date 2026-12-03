# unslop-gate.sh: the cases for hooks/unslop-gate.sh and
# hooks/unslop-commit-gate.sh on the session logs of each harness. tests/run.sh
# sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# The repo root holds a real README.md outside temp folders, which
# prose_files skips.
repo_root="$(cd "$here/../.." && pwd -P)"
readme="$repo_root/README.md"

# new_log <harness> <line>...: a fresh temp folder T and in it the session
# log `log` of those lines, its cwd the repo root.
new_log() {
  T="$(cd "$(mktemp -d)" && pwd -P)"
  log="$T/log.jsonl"
  hook_log "$log" "$1" "$repo_root" "${@:2}"
}

# readme_log <harness> [load]: new_log of a README.md write, and then an
# unslop load when asked.
readme_log() {
  if [ "${2:-}" = load ]; then
    new_log "$1" "$(hook_call "$1" write "$readme")" "$(hook_call "$1" load unslop)"
  else
    new_log "$1" "$(hook_call "$1" write "$readme")"
  fi
}

# stop_payload <harness> <log>: the Stop payload that names that log.
stop_payload() {
  case "$1" in
    antigravity) jq -cn --arg t "$2" '{transcriptPath: $t}' ;;
    *) jq -cn --arg t "$2" '{transcript_path: $t}' ;;
  esac
}

# commit_payload <harness> <log>: the payload of a `git commit` shell call.
commit_payload() {
  case "$1" in
    claude) jq -cn --arg t "$2" '{transcript_path: $t, tool_name: "Bash", tool_input: {command: "git commit -m x"}}' ;;
    codex) jq -cn --arg t "$2" '{transcript_path: $t, tool_name: "exec_command", tool_input: {cmd: "git commit -m x"}}' ;;
    antigravity) jq -cn --arg t "$2" '{transcriptPath: $t, toolCall: {name: "run_command", args: {CommandLine: "git commit -m x"}}}' ;;
  esac
}

# shell_call <cmd>: a Codex function_call line whose arguments are JSON text,
# so a quote in the command is \" in the log, as Codex writes it.
shell_call() {
  jq -cn --arg c "$1" '{type: "response_item", payload: {type: "function_call", name: "exec_command", arguments: ({cmd: $c} | tojson)}}'
}

# exec_call <input>: a Codex custom_tool_call line named exec with that input.
exec_call() {
  jq -cn --arg i "$1" '{type: "response_item", payload: {type: "custom_tool_call", name: "exec", input: $i}}'
}

heredoc_to() { printf 'cat > %s <<'"'"'EOF'"'"'\nnew\nEOF' "$1"; }

# Given: a log that writes README.md, with no unslop load
# When: a stop / a commit; Then: the gate blocks or denies, naming README.md
stop_after_write() { readme_log "$1"; hook_check unslop-gate "$1" "$(stop_payload "$1" "$log")" "$2" "$readme"; }
commit_after_write() { readme_log "$1"; hook_check unslop-commit-gate "$1" "$(commit_payload "$1" "$log")" deny "$readme"; }
# Given: the same log with an unslop load after the write
# When: a stop / a commit; Then: the gate lets it through
stop_after_load() { readme_log "$1" load; hook_check unslop-gate "$1" "$(stop_payload "$1" "$log")" ""; }
commit_after_load() { readme_log "$1" load; hook_check unslop-commit-gate "$1" "$(commit_payload "$1" "$log")" ""; }

t_unslop_claude_blocks() { stop_after_write claude block; }
t_unslop_codex_blocks() { stop_after_write codex block; }
t_unslop_antigravity_blocks() { stop_after_write antigravity continue; }
t_unslop_claude_after_load() { stop_after_load claude; }
t_unslop_codex_after_load() { stop_after_load codex; }
t_unslop_antigravity_after_load() { stop_after_load antigravity; }
t_unslop_commit_claude_denies() { commit_after_write claude; }
t_unslop_commit_codex_denies() { commit_after_write codex; }
t_unslop_commit_antigravity_denies() { commit_after_write antigravity; }
t_unslop_commit_claude_after_load() { commit_after_load claude; }
t_unslop_commit_codex_after_load() { commit_after_load codex; }
t_unslop_commit_antigravity_after_load() { commit_after_load antigravity; }

t_unslop_commit_claude_subagent_own_log() {
  # Given: the parent log writes README.md with no load; the subagent's own
  # log, beside it in <session>/subagents/, writes it and loads unslop
  readme_log claude
  mkdir -p "$T/s1/subagents"
  hook_log "$T/s1/subagents/agent-a1.jsonl" claude "$repo_root" "$(hook_call claude write "$readme")" "$(hook_call claude load unslop)"
  # When, Then
  hook_check unslop-commit-gate claude "$(commit_payload claude "$log" | jq -c '. + {session_id: "s1", agent_id: "a1"}')" ""
}

t_unslop_codex_quoted_redirect() {
  # Given: a Codex log that writes README.md through cat > "README.md"
  new_log codex "$(shell_call "$(heredoc_to '"README.md"')")"
  # When, Then
  hook_check unslop-gate codex "$(stop_payload codex "$log")" block "$readme"
}

t_unslop_codex_quoted_redirect_in_exec() {
  # Given: the same write inside a custom_tool_call named exec
  new_log codex "$(exec_call 'tools.exec_command({cmd:"cat > \"README.md\" <<'"'"'EOF'"'"'\nnew\nEOF"})')"
  # When, Then
  hook_check unslop-gate codex "$(stop_payload codex "$log")" block "$readme"
}

t_unslop_codex_escaped_quote_in_exec() {
  # Given: an exec literal whose path ends next to an escaped quote,
  # bash -lc \"cat > README.md\"
  new_log codex "$(exec_call 'tools.exec_command({cmd:"bash -lc \"cat > README.md\""})')"
  # When, Then
  hook_check unslop-gate codex "$(stop_payload codex "$log")" block "$readme"
}

t_unslop_codex_backtick_in_exec() {
  # Given: an exec call whose command is a JavaScript template literal, as
  # Codex writes some, with a raw newline in it
  new_log codex "$(exec_call 'tools.exec_command({cmd: `cat > README.md <<EOF
new
EOF`})')"
  # When, Then
  hook_check unslop-gate codex "$(stop_payload codex "$log")" block "$readme"
}

t_unslop_codex_unreadable_command() {
  # Given: a function_call whose arguments are not JSON
  new_log codex "$(jq -cn '{type: "response_item", payload: {type: "function_call", name: "exec_command", arguments: "{cmd: broken > README.md"}}')"
  # When, Then
  hook_check unslop-gate codex "$(stop_payload codex "$log")" ""
}

t_unslop_codex_quoted_tee() {
  # Given: a Codex log that writes README.md through tee "README.md"
  new_log codex "$(shell_call 'echo x | tee "README.md"')"
  # When, Then
  hook_check unslop-gate codex "$(stop_payload codex "$log")" block "$readme"
}

t_unslop_codex_quoted_append() {
  # Given: a Codex log that writes README.md through >> "README.md"
  new_log codex "$(shell_call 'echo x >> "README.md"')"
  # When, Then
  hook_check unslop-gate codex "$(stop_payload codex "$log")" block "$readme"
}

t_unslop_commit_codex_quoted_redirect() {
  # Given: the log of the quoted redirect case
  new_log codex "$(shell_call "$(heredoc_to '"README.md"')")"
  # When, Then
  hook_check unslop-commit-gate codex "$(commit_payload codex "$log")" deny
}

t_unslop_codex_unquoted_redirect() {
  # Given: a Codex log that writes README.md through cat > README.md
  new_log codex "$(shell_call "$(heredoc_to 'README.md')")"
  # When, Then
  hook_check unslop-gate codex "$(stop_payload codex "$log")" block "$readme"
}

t_unslop_codex_single_quoted_redirect() {
  # Given: a Codex log that writes README.md through cat > 'README.md'
  new_log codex "$(shell_call "$(heredoc_to "'README.md'")")"
  # When, Then
  hook_check unslop-gate codex "$(stop_payload codex "$log")" block "$readme"
}

t_unslop_codex_quoted_non_prose() {
  # Given: the quoted redirect log, its target LICENSE, which exists and is
  # not prose
  new_log codex "$(shell_call "$(heredoc_to '"LICENSE"')")"
  # When, Then
  hook_check unslop-gate codex "$(stop_payload codex "$log")" ""
}

cases=(
  "unslop-gate blocks a claude stop after a README write|t_unslop_claude_blocks"
  "unslop-gate blocks a codex stop after a README write|t_unslop_codex_blocks"
  "unslop-gate blocks an antigravity stop after a README write|t_unslop_antigravity_blocks"
  "unslop-gate lets a claude stop through after an unslop load|t_unslop_claude_after_load"
  "unslop-gate lets a codex stop through after an unslop load|t_unslop_codex_after_load"
  "unslop-gate lets an antigravity stop through after an unslop load|t_unslop_antigravity_after_load"
  "unslop-commit-gate denies a claude commit after a README write|t_unslop_commit_claude_denies"
  "unslop-commit-gate denies a codex commit after a README write|t_unslop_commit_codex_denies"
  "unslop-commit-gate denies an antigravity commit after a README write|t_unslop_commit_antigravity_denies"
  "unslop-commit-gate lets a claude commit through after an unslop load|t_unslop_commit_claude_after_load"
  "unslop-commit-gate lets a codex commit through after an unslop load|t_unslop_commit_codex_after_load"
  "unslop-commit-gate lets an antigravity commit through after an unslop load|t_unslop_commit_antigravity_after_load"
  "unslop-commit-gate lets a claude subagent commit after its own log loaded unslop|t_unslop_commit_claude_subagent_own_log"
  "unslop-gate blocks a codex quoted redirect|t_unslop_codex_quoted_redirect"
  "unslop-gate blocks a codex quoted redirect in exec|t_unslop_codex_quoted_redirect_in_exec"
  "unslop-gate reads a codex path that ends next to an escaped quote|t_unslop_codex_escaped_quote_in_exec"
  "unslop-gate reads a codex command in backticks|t_unslop_codex_backtick_in_exec"
  "unslop-gate lets a stop through when a codex command cannot be read|t_unslop_codex_unreadable_command"
  "unslop-gate blocks a codex quoted tee|t_unslop_codex_quoted_tee"
  "unslop-gate blocks a codex quoted append|t_unslop_codex_quoted_append"
  "unslop-commit-gate denies a codex commit after a quoted redirect|t_unslop_commit_codex_quoted_redirect"
  "unslop-gate still blocks an unquoted target|t_unslop_codex_unquoted_redirect"
  "unslop-gate still blocks a single-quoted target|t_unslop_codex_single_quoted_redirect"
  "unslop-gate lets a quoted write of a non-prose file through|t_unslop_codex_quoted_non_prose"
)
