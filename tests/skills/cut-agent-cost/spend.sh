# spend.sh: the cases for cut-agent-cost's spend.py.
# tests/run.sh sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
SP="$here/../../../skills/cut-agent-cost/scripts/spend.py"
DAY=(--since 2026-10-01 --until 2026-10-01)

# sp_home <price file>: a fresh home T, in UTC, whose price list is that JSON.
sp_home() {
  temp_folder; export HOME="$T/home" TZ=UTC
  fake_curl
  printf '%s\n' "$1" > "$FAKE_CURL/GET_BerriAI_litellm_main_model_prices_and_context_window.json.json"
}

# sp_prices: the price list most cases use, a round price per kind of token.
sp_prices() {
  jq -nc '{input_cost_per_token: 0.001, cache_read_input_token_cost: 0.0001, output_cost_per_token: 0.01} as $p
    | {"model-a": ($p + {cache_creation_input_token_cost: 0.002, cache_creation_input_token_cost_above_1hr: 0.004}), "model-b": $p, "gemini/model-c": $p}'
}

# sp_reply <file> <id> <time> <model> <usage> [<content>]: one row of a Claude
# reply in a T3 Code chat.
sp_reply() {
  jq -nc --arg id "$2" --arg at "2026-10-01T$3Z" --arg m "$4" --argjson u "$5" --argjson c "${6:-[]}" \
    '{type: "assistant", timestamp: $at, entrypoint: "t3-code", effort: "high", message: {id: $id, role: "assistant", model: $m, content: $c, usage: $u}}' >> "$1"
}

# sp_claude <file> <cwd> <prompt> <id> <time> <model>: a Claude chat with one
# reply that the log holds on two rows. At model-a's price it costs $5.2.
sp_claude() {
  local usage='{"input_tokens": 100, "cache_creation_input_tokens": 1000, "cache_creation": {"ephemeral_1h_input_tokens": 1000, "ephemeral_5m_input_tokens": 0}, "cache_read_input_tokens": 10000, "output_tokens": 1}'
  claude_chat "$1" "$2" "$3"
  sp_reply "$1" "$4" "$5" "$6" "$usage"
  sp_reply "$1" "$4" "$5" "$6" "$(jq -c '.output_tokens = 10' <<<"$usage")"
}

# sp_codex_count <file> <time> <total>: one token_count line of a Codex rollout.
sp_codex_count() {
  jq -nc --arg at "$2" --argjson t "$3" '{type: "event_msg", timestamp: $at, payload: {type: "token_count", info: {total_token_usage: {total_tokens: $t}, last_token_usage: {input_tokens: 11000, cached_input_tokens: 10000, output_tokens: 10}}}}' >> "$1"
}

# sp_agy_request <db> [<input> <output> <write> <read>]: the chat's one model
# request with those tokens, and the step that holds its time.
sp_agy_request() {
  agy_python "$@" <<'PY'
import sqlite3, sys

tokens = [int(n) for n in sys.argv[2:]] or [100, 10, 1000, 10000]
usage = b"".join(field(num, n) for num, n in enumerate(tokens, 2)) + field(11, "r1")
db = sqlite3.connect(sys.argv[1])
db.execute("create table gen_metadata (idx integer, data blob)")
db.execute("insert into gen_metadata values (0, ?)", (field(1, field(4, usage) + field(19, "model-c") + field(21, "Model C (Medium)")),))
db.execute("insert into steps values (2, 15, ?, ?)", (field(1, field(1, 1790848800)) + field(20, field(3, 0)), field(1, 15)))
db.commit()
PY
}

t_sp_each_harness() {
  # Given
  sp_home "$(sp_prices)"
  sp_claude "$HOME/.claude/projects/-p-app/s1.jsonl" /p/app "fix it" m1 10:00:00 model-a
  codex_chat c1 /p/app "fix it"
  local f; f="$(codex_log c1)"
  jq -nc '{type: "turn_context", payload: {model: "model-b", effort: "high"}}' >> "$f"
  sp_codex_count "$f" 2026-10-01T10:00:00Z 11010
  sp_codex_count "$f" 2026-10-01T10:00:01Z 11010
  sp_codex_count "$f" 2026-10-02T10:00:00Z 22020
  agy_chat "$HOME/.gemini/antigravity-cli/conversations/a1.db" /p/app "fix it" "done"
  sp_agy_request "$HOME/.gemini/antigravity-cli/conversations/a1.db"
  # When
  run python3 "$SP" --all-projects "${DAY[@]}"
  # Then
  eq spend '0 {"antigravity":2.2,"claude":5.2,"codex":2.1,"T3 Code":5.2,"outside T3 Code":4.3}' "$code $(jq -c '[(.harnesses[] | {(.harness): .usd}), (.places[] | {(.name): .usd})] | add' <<<"$out")"
}

t_sp_no_price() {
  # Given
  sp_home "$(sp_prices)"
  sp_claude "$HOME/.claude/projects/-p-app/s1.jsonl" /p/app "fix it" m1 10:00:00 model-new
  agy_chat "$HOME/.gemini/antigravity-cli/conversations/a1.db" /p/app "fix it" "done"
  agy_chat "$HOME/.gemini/antigravity-cli/conversations/a2.db" /p/app "fix it" "done"
  sp_agy_request "$HOME/.gemini/antigravity-cli/conversations/a2.db" 0 0 0 0
  # When
  run python3 "$SP" --all-projects "${DAY[@]}"
  # Then
  eq missing '0 {"claude":null,"antigravity":null} ["Antigravity","model-new"]' "$code $(jq -c '[.harnesses[] | {(.harness): .usd}] | add | {claude, antigravity}' <<<"$out") $(jq -c '[.not_measured[].what | select(. == "Antigravity" or . == "model-new")] | sort' <<<"$out")"
}

t_sp_helper_counts_for_skill() {
  # Given
  sp_home "$(sp_prices)"
  local chats="$HOME/.claude/projects/-p-app"
  mkdir -p "$HOME/.claude/skills/ship"
  sp_claude "$chats/s1.jsonl" /p/app "<command-name>/ship</command-name>" m1 10:00:00 model-a
  sp_claude "$chats/s1/subagents/agent-1.jsonl" /p/app "walk it" m2 10:01:00 model-a
  printf '{"agentType": "walker"}\n' > "$chats/s1/subagents/agent-1.meta.json"
  sp_claude "$HOME/.claude/projects/-p-other/s2.jsonl" /p/other "fix it" m3 10:00:00 model-a
  # When
  run python3 "$SP" --root /p/app "${DAY[@]}"
  # Then
  eq spend '0 {"total_usd":10.4,"projects":[{"name":"app","usd":10.4}],"skills":[{"name":"ship","usd":10.4}],"helpers":[{"name":"walker","usd":5.2}]}' "$code $(jq -c '{total_usd, projects, skills, helpers}' <<<"$out")"
}

t_sp_no_folder() {
  # Given
  sp_home "$(sp_prices)"; repo
  mkdir -p "$R/.claude/skills/ship"
  sp_claude "$HOME/.claude/projects/-p-app/s1.jsonl" "$R" "<command-name>/ship</command-name>" m1 10:00:00 model-a
  sp_claude "$HOME/.claude/projects/-p-none/s2.jsonl" "" "<command-name>/ship</command-name>" m2 10:00:00 model-a
  # When
  run python3 "$SP" --all-projects "${DAY[@]}"
  # Then
  eq spend '0 {"repo":5.2,"no project":5.2,"ship":5.2,"no skill":5.2}' "$code $(jq -c '[(.projects + .skills)[] | {(.name): .usd}] | add | {repo, "no project", ship, "no skill"}' <<<"$out")"
}

t_sp_agy_output() {
  # Given
  sp_home "$(sp_prices)"
  local db="$HOME/.gemini/antigravity-cli/conversations/a1.db"
  agy_chat "$db" /p/app "fix it" "done"
  # An edit whose record holds the whole file, and a read that gave the model 40,000 characters.
  agy_python "$db" <<'PY'
import sqlite3, sys

def call(tool, record, given):
    return field(5, field(4, field(2, tool) + field(3, "{}"))) + field(140, field(1, record) + field(2, field(1, given)))

def reply(n, usage):
    return field(1, field(4, usage + field(11, f"r{n}")) + field(19, "model-c"))

db = sqlite3.connect(sys.argv[1])
db.execute("create table gen_metadata (idx integer, data blob)")
db.executemany("insert into gen_metadata values (?, ?)", [(0, reply(0, field(2, 1000))), (1, reply(1, field(5, 100000)))])
when = field(1, field(1, 1790848800))
db.executemany("insert into steps values (?, 132, ?, ?)", [
    (2, when + field(20, field(3, 0)), call("edit_file", "x" * 40000, "ok")),
    (3, when + field(20, field(3, 0)), call("read_file", "", "x" * 40000))])
db.execute("insert into steps values (4, 15, ?, ?)", (when + field(20, field(3, 1)), field(1, 15)))
db.commit()
PY
  # When
  run python3 "$SP" --all-projects "${DAY[@]}"
  # Then
  eq outputs '0 {"count":1,"usd":1}' "$code $(jq -c '.causes.output | {count, usd: (.usd + 0)}' <<<"$out")"
}

t_sp_each_cause() {
  # Given
  sp_home '{"claude-a": {"input_cost_per_token": 0.00001, "cache_creation_input_token_cost": 0.00002, "cache_read_input_token_cost": 0.000001, "output_cost_per_token": 0}}'
  printf '%s\n' '{"scores": [{"name": "A", "model": "claude-a", "effort": "high", "score": 50, "costUsd": 2}, {"name": "B", "model": "claude-b", "effort": "medium", "score": 48, "costUsd": 1}]}' \
    > "$FAKE_CURL/GET_api_v1_benchmarks_aa-frontiercode-2-0.json"
  local f="$HOME/.claude/projects/-p-app/s1.jsonl"
  claude_chat "$f" /p/app "fix it"
  sp_reply "$f" m1 10:00:00 claude-a '{"input_tokens": 0, "cache_creation_input_tokens": 100000, "cache_read_input_tokens": 0, "output_tokens": 0}' \
    '[{"type": "tool_use", "id": "t1", "name": "Bash", "input": {"command": "git diff"}}]'
  jq -nc '{type: "user", timestamp: "2026-10-01T10:00:30Z", message: {role: "user", content: [{type: "tool_result", tool_use_id: "t1", content: ("x" * 40000)}]}}' >> "$f"
  sp_reply "$f" m2 10:01:00 claude-a '{"input_tokens": 0, "cache_creation_input_tokens": 200000, "cache_read_input_tokens": 100000, "output_tokens": 0}'
  sp_reply "$f" m3 12:01:00 claude-a '{"input_tokens": 0, "cache_creation_input_tokens": 300000, "cache_read_input_tokens": 0, "output_tokens": 0}'
  # When
  run python3 "$SP" --all-projects "${DAY[@]}"
  # Then
  # jq 1.7 prints a 2.0 as it read it; the sum makes it 2, as in jq 1.6.
  eq spend '0 {"total":12.1,"long":2,"resumed":5.7,"start":4.1,"output":0.4,"cheaper":[{"model":"claude-b","effort":"medium","saving_usd":6.05}]}' "$code $(jq -c '{total: .total_usd, long: (.causes.long.usd + 0), resumed: .causes.resumed.usd, start: .causes.start.usd, output: .causes.output.usd, cheaper: [.causes.model.groups[0].cheaper[] | {model, effort, saving_usd}]}' <<<"$out")"
}

cases=(
  "spend: each harness|t_sp_each_harness"
  "spend: a model with no price|t_sp_no_price"
  "spend: a helper counts for its skill|t_sp_helper_counts_for_skill"
  "spend: a chat with no folder|t_sp_no_folder"
  "spend: an Antigravity output is what the model got|t_sp_agy_output"
  "spend: each cause|t_sp_each_cause"
)
