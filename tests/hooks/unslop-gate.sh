# unslop-gate.sh: the cases for hooks/unslop-gate.sh and
# hooks/unslop-commit-gate.sh on Codex session logs. tests/run.sh sources
# this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# The repo root holds a real README.md outside temp folders, which
# prose_files skips.
repo_root="$(cd "$here/../.." && pwd -P)"

# gate <name> <payload>: run hooks/<name>.sh for Codex on the payload, in a
# fresh temp folder T that is also its TMPDIR.
gate() {
  printf '%s' "$2" > "$T/payload.json"
  run env TMPDIR="$T" bash "$here/../../hooks/$1.sh" codex < "$T/payload.json"
}

# codex_log <payload json>: write the Codex log `log` in a fresh temp folder
# T: a session_meta whose cwd is the repo root, then one response_item with
# the payload.
codex_log() {
  T="$(cd "$(mktemp -d)" && pwd -P)"
  log="$T/log.jsonl"
  jq -cn --arg c "$repo_root" '{type:"session_meta",payload:{cwd:$c}}' > "$log"
  jq -cn --argjson p "$1" '{type:"response_item",payload:$p}' >> "$log"
}

# shell_call <cmd>: a function_call payload whose arguments are JSON text, so
# a quote in the command is \" in the log, as Codex writes it.
shell_call() {
  jq -cn --arg c "$1" '{type:"function_call",name:"exec_command",arguments:({cmd:$c}|tojson)}'
}

# stop_gate <log>: run unslop-gate on a Stop payload for that log.
stop_gate() { gate unslop-gate "$(jq -cn --arg t "$1" '{transcript_path:$t}')"; }

heredoc_to() { printf 'cat > %s <<'"'"'EOF'"'"'\nnew\nEOF' "$1"; }

t_unslop_codex_quoted_redirect() {
  # Given: a Codex log that writes README.md through cat > "README.md"
  codex_log "$(shell_call "$(heredoc_to '"README.md"')")"
  # When
  stop_gate "$log"
  # Then
  eq exit 0 "$code"
  has stdout '"decision": "block"' "$out"
  has stdout "$repo_root/README.md" "$out"
}

t_unslop_codex_quoted_redirect_in_exec() {
  # Given: the same write inside a custom_tool_call named exec
  codex_log "$(jq -cn --arg i 'tools.exec_command({cmd:"cat > \"README.md\" <<'"'"'EOF'"'"'\nnew\nEOF"})' '{type:"custom_tool_call",name:"exec",input:$i}')"
  # When
  stop_gate "$log"
  # Then
  eq exit 0 "$code"
  has stdout '"decision": "block"' "$out"
  has stdout "$repo_root/README.md" "$out"
}

t_unslop_codex_quoted_tee() {
  # Given: a Codex log that writes README.md through tee "README.md"
  codex_log "$(shell_call 'echo x | tee "README.md"')"
  # When
  stop_gate "$log"
  # Then
  eq exit 0 "$code"
  has stdout '"decision": "block"' "$out"
  has stdout "$repo_root/README.md" "$out"
}

t_unslop_codex_quoted_append() {
  # Given: a Codex log that writes README.md through >> "README.md"
  codex_log "$(shell_call 'echo x >> "README.md"')"
  # When
  stop_gate "$log"
  # Then
  eq exit 0 "$code"
  has stdout '"decision": "block"' "$out"
  has stdout "$repo_root/README.md" "$out"
}

t_unslop_commit_codex_quoted_redirect() {
  # Given: the log of the quoted redirect case
  codex_log "$(shell_call "$(heredoc_to '"README.md"')")"
  # When
  gate unslop-commit-gate "$(jq -cn --arg t "$log" '{transcript_path:$t,tool_name:"exec_command",tool_input:{cmd:"git commit -m x"}}')"
  # Then
  eq exit 0 "$code"
  has stdout '"permissionDecision": "deny"' "$out"
}

t_unslop_codex_unquoted_redirect() {
  # Given: a Codex log that writes README.md through cat > README.md
  codex_log "$(shell_call "$(heredoc_to 'README.md')")"
  # When
  stop_gate "$log"
  # Then
  eq exit 0 "$code"
  has stdout '"decision": "block"' "$out"
  has stdout "$repo_root/README.md" "$out"
}

t_unslop_codex_single_quoted_redirect() {
  # Given: a Codex log that writes README.md through cat > 'README.md'
  codex_log "$(shell_call "$(heredoc_to "'README.md'")")"
  # When
  stop_gate "$log"
  # Then
  eq exit 0 "$code"
  has stdout '"decision": "block"' "$out"
  has stdout "$repo_root/README.md" "$out"
}

t_unslop_codex_quoted_non_prose() {
  # Given: the quoted redirect log, its target LICENSE, which exists and is
  # not prose
  codex_log "$(shell_call "$(heredoc_to '"LICENSE"')")"
  # When
  stop_gate "$log"
  # Then
  eq exit 0 "$code"
  eq stdout "" "$out"
}

cases=(
  "unslop-gate blocks a codex quoted redirect|t_unslop_codex_quoted_redirect"
  "unslop-gate blocks a codex quoted redirect in exec|t_unslop_codex_quoted_redirect_in_exec"
  "unslop-gate blocks a codex quoted tee|t_unslop_codex_quoted_tee"
  "unslop-gate blocks a codex quoted append|t_unslop_codex_quoted_append"
  "unslop-commit-gate denies a codex commit after a quoted redirect|t_unslop_commit_codex_quoted_redirect"
  "unslop-gate still blocks an unquoted target|t_unslop_codex_unquoted_redirect"
  "unslop-gate still blocks a single-quoted target|t_unslop_codex_single_quoted_redirect"
  "unslop-gate lets a quoted write of a non-prose file through|t_unslop_codex_quoted_non_prose"
)
