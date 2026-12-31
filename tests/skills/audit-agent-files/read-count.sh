# read-count.sh: the cases for audit-agent-files's read_count.py.
# tests/run.sh sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
RC="$here/../../../skills/audit-agent-files/scripts/read_count.py"

# rc_claude <session file> <cwd> <path>...: a Claude Code session with one
# prompt, then one Read of each path.
rc_claude() {
  local f="$1" cwd="$2"; shift 2
  mkdir -p "$(dirname "$f")"
  jq -nc --arg cwd "$cwd" '{type: "user", cwd: $cwd, message: {role: "user", content: "read the docs"}}' > "$f"
  local p
  for p in "$@"; do
    jq -nc --arg cwd "$cwd" --arg p "$p" '{type: "assistant", cwd: $cwd, message: {role: "assistant", content: [{type: "tool_use", name: "Read", input: {file_path: $p}}]}}' >> "$f"
  done
}

# rc_codex <id> <cwd> <command>...: a Codex rollout of today in <cwd> that runs
# each command through exec_command, in <cwd>.
rc_codex() {
  local id="$1" cwd="$2"; shift 2
  local d="$HOME/.codex/sessions/$(date +%Y/%m/%d)"; mkdir -p "$d"
  local f="$d/rollout-2026-12-04T10-00-00-$id.jsonl"
  jq -nc --arg id "$id" --arg cwd "$cwd" '{type: "session_meta", payload: {id: $id, cwd: $cwd, timestamp: "2026-12-04T10:00:00Z", source: "cli"}}' > "$f"
  jq -nc '{type: "response_item", payload: {type: "message", role: "user", content: [{type: "input_text", text: "read the docs"}]}}' >> "$f"
  local c
  for c in "$@"; do
    jq -nc --arg c "$c" --arg cwd "$cwd" '{type: "response_item", payload: {type: "function_call", name: "exec_command", arguments: ({cmd: $c, workdir: $cwd} | tojson)}}' >> "$f"
  done
}

# rc_old <file>: set the file's mtime 40 days back.
rc_old() { python3 -c 'import os,sys,time; t=time.time()-40*86400; os.utime(sys.argv[1],(t,t))' "$1"; }

# rc_reads <path>: the reads of one file in the last output.
rc_reads() { printf '%s' "$out" | jq -r --arg p "$1" '.files[] | select(.path == $p) | .reads'; }

# rc_three: repo R with docs/a.md, read today by one session of each harness,
# and 40 days ago by one more Claude session.
rc_three() {
  repo; mkdir -p docs; printf 'A.\n' > docs/a.md; git add docs; git commit -qm docs
  rc_claude "$HOME/.claude/projects/-repo/s1.jsonl" "$R" "$R/docs/a.md"
  rc_claude "$HOME/.claude/projects/-repo/s2.jsonl" "$R" "$R/docs/a.md"; rc_old "$HOME/.claude/projects/-repo/s2.jsonl"
  rc_codex c1 "$R" "cat docs/a.md"
  agy_chat "$HOME/.gemini/antigravity-cli/conversations/a1.db" "$R" "read the docs" "done"
  agy_call "$HOME/.gemini/antigravity-cli/conversations/a1.db" read_file "{\"Path\":\"$R/docs/a.md\"}"
}

t_rc_each_harness() {
  # Given
  rc_three
  # When
  run python3 "$RC" --root "$R"
  # Then
  eq reads "0 3" "$code $(rc_reads docs/a.md)"
}

t_rc_since() {
  # Given
  rc_three
  # When
  run python3 "$RC" --root "$R" --since "$(days_ago 45)"
  # Then
  eq reads "0 4" "$code $(rc_reads docs/a.md)"
}

t_rc_failed_harness() {
  # Given
  rc_three
  fa_fake 'def find(scope, query):
    raise RuntimeError("boom")'
  mkdir -p "$T/skills/audit-agent-files/scripts"; cp "$RC" "$T/skills/audit-agent-files/scripts/"
  # When
  run python3 "$T/skills/audit-agent-files/scripts/read_count.py" --root "$R"
  # Then
  eq failed '0 fake finder failed: RuntimeError: boom 3' "$code $(printf '%s' "$out" | jq -r '.harnesses[] | select(.harness == "fake") | .error') $(rc_reads docs/a.md)"
}

t_rc_paths() {
  # Given
  repo; export WORKTREES_ROOT="$T/wts"; git remote add origin https://github.com/acme/shop.git
  mkdir -p docs skills/demo/references
  for f in b c d e f g h i j; do printf '%s\n' "$f" > "docs/$f.md"; done
  printf 'Demo.\n' > skills/demo/SKILL.md; printf 'R.\n' > skills/demo/references/r.md
  git add docs skills; git commit -qm docs; git worktree add -q "$T/wt" -b wt
  mkdir -p "$HOME/.claude/skills"; ln -s "$R/skills/demo" "$HOME/.claude/skills/demo"
  local p="$HOME/.claude/projects/-repo"
  rc_claude "$p/s1.jsonl" "$R" "$HOME/.claude/skills/demo/references/r.md" "$T/wt/docs/b.md" "$R/docs/c.md" "$T/wts/acme/shop/feat-x/docs/f.md" "$HOME/.t3/worktrees/repo/feat-y-0a1b2c3d/docs/j.md"
  rc_claude "$p/s1/subagents/agent-1.jsonl" "$R" "$R/docs/c.md" "$R/docs/g.md"
  rc_claude "$p/s3.jsonl" "$T/wt" "$T/wt/docs/h.md"
  jq -nc --arg cwd "$T/wt" '{type: "assistant", cwd: $cwd, message: {role: "assistant", content: [{type: "tool_use", name: "Bash", input: {command: "cat ~/.claude/skills/demo/SKILL.md"}}]}}' >> "$p/s3.jsonl"
  jq -nc --arg cwd "$T/wt" '{type: "assistant", cwd: $cwd, message: {role: "assistant", content: [{type: "tool_use", name: "Bash", input: {command: "cat > docs/i.md <<'"'EOF'"'\nI.\nEOF"}}]}}' >> "$p/s3.jsonl"
  rc_codex c1 "$R" "cd docs && sed -n 1,5p d.md" "head -n 3 docs/e.md"
  # When
  run python3 "$RC" --root "$R"
  # Then
  eq reads '["docs/b.md 1","docs/c.md 1","docs/d.md 1","docs/e.md 1","docs/f.md 1","docs/g.md 1","docs/h.md 1","docs/j.md 1","skills/demo/SKILL.md 1","skills/demo/references/r.md 1"]' "$(printf '%s' "$out" | jq -c '[.files[] | select(.reads > 0) | "\(.path) \(.reads)"]')"
}

t_rc_skill_runs() {
  # Given
  repo; mkdir -p skills/demo; printf 'Demo.\n' > skills/demo/SKILL.md; git add skills; git commit -qm demo
  local p="$HOME/.claude/projects/-repo"; mkdir -p "$p"
  jq -nc --arg cwd "$R" '{type: "user", cwd: $cwd, message: {role: "user", content: "<command-message>demo</command-message>\n<command-name>/demo</command-name>"}}' > "$p/c1.jsonl"
  rc_claude "$p/c2.jsonl" "$R"
  jq -nc --arg cwd "$R" '{type: "assistant", cwd: $cwd, message: {role: "assistant", content: [{type: "tool_use", name: "Skill", input: {skill: "demo"}}]}}' >> "$p/c2.jsonl"
  rc_codex x1 "$R"
  jq -nc '{type: "response_item", payload: {type: "message", role: "user", content: [{type: "input_text", text: "$demo tidy the notes"}]}}' >> "$HOME/.codex/sessions/$(date +%Y/%m/%d)/rollout-2026-12-04T10-00-00-x1.jsonl"
  rc_codex x2 "$R" "cat skills/demo/SKILL.md"
  agy_chat "$HOME/.gemini/antigravity-cli/conversations/a1.db" "$R" "run the demo" "done"
  agy_call "$HOME/.gemini/antigravity-cli/conversations/a1.db" read_file "{\"Path\":\"$R/skills/demo/SKILL.md\"}"
  # When
  run python3 "$RC" --root "$R"
  # Then
  eq runs '[{"name":"demo","runs":5}]' "$(printf '%s' "$out" | jq -c '.skills')"
}

t_rc_everywhere() {
  # Given
  repo; mkdir -p skills/demo core
  printf 'Read `../../core/guide.md` first.\n' > skills/demo/SKILL.md
  printf 'Guide.\n' > core/guide.md; printf 'Words.\n' > CONTEXT.md
  git add skills CONTEXT.md; git add -f core/guide.md; git commit -qm demo
  mkdir -p "$HOME/.claude/skills"; ln -s "$R/skills/demo" "$HOME/.claude/skills/demo"
  rc_claude "$HOME/.claude/projects/-p-other/s1.jsonl" /p/other "$R/skills/demo/SKILL.md" "$R/core/guide.md" "$R/CONTEXT.md"
  # When
  run python3 "$RC" --root "$R"
  # Then
  eq everywhere "{\"files\":[\"CONTEXT.md 0\",\"core/guide.md 1\",\"skills/demo/SKILL.md 1\"],\"homes\":[\"$R\"]}" "$(printf '%s' "$out" | jq -c '{files: [.files[] | select(.path | IN("CONTEXT.md","core/guide.md","skills/demo/SKILL.md")) | "\(.path) \(.reads)"], homes: .homes}')"
}

t_rc_codex_exec() {
  # Given
  repo; mkdir -p docs; for f in a b c; do printf '%s\n' "$f" > "docs/$f.md"; done; git add docs; git commit -qm docs
  rc_codex x1 "$R"
  local js='const r = await tools.web__run({q:"x"}); const a = await tools.exec_command({cmd:"cat docs/a.md",workdir:"'"$R"'",max_output_tokens:100}); const b = await tools.exec_command({"cmd":"head -n 2 docs/b.md"}); text(a.output);'
  jq -nc --arg js "$js" '{type: "response_item", payload: {type: "custom_tool_call", name: "exec", input: $js}}' >> "$HOME/.codex/sessions/$(date +%Y/%m/%d)/rollout-2026-12-04T10-00-00-x1.jsonl"
  # When
  run python3 "$RC" --root "$R"
  # Then
  eq reads '["docs/a.md 1","docs/b.md 1"]' "$(printf '%s' "$out" | jq -c '[.files[] | select(.reads > 0) | "\(.path) \(.reads)"]')"
}

cases=(
  "read-count counts each harness's sessions that read a file in the last 30 days|t_rc_each_harness"
  "read-count counts older sessions from the since day|t_rc_since"
  "read-count names a harness whose finder failed|t_rc_failed_harness"
  "read-count counts reads through links, worktrees, helpers, and shell commands|t_rc_paths"
  "read-count counts a skill run from each harness's sign|t_rc_skill_runs"
  "read-count counts other projects' sessions only for files a skill link reaches|t_rc_everywhere"
  "read-count reads every shell call a Codex exec wrapper makes, with JavaScript arguments|t_rc_codex_exec"
)
