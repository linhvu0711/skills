# sessions-find-all.sh: the cases for the core's sessions/find_all.py.
# tests/run.sh sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
S="$here/../../core/sessions/find_all.py"

# fa_home: a fresh HOME with one Claude session and one Codex rollout of
# /p/app, both changed today, and no Antigravity folder.
fa_home() {
  T="$(cd "$(mktemp -d)" && pwd -P)"; export HOME="$T/home"
  mkdir -p "$HOME/.claude/projects/-p-app"
  printf '{"type":"user","message":{"role":"user","content":"fix the export"},"timestamp":"2026-10-01T10:00:00Z","cwd":"/p/app","sessionId":"s1"}\n' > "$HOME/.claude/projects/-p-app/s1.jsonl"
  local d="$HOME/.codex/sessions/$(date +%Y/%m/%d)"; mkdir -p "$d"
  printf '{"type":"session_meta","payload":{"id":"c1","cwd":"/p/app","timestamp":"2026-10-01T10:00:00Z","source":"cli"}}\n' > "$d/rollout-2026-10-01T10-00-00-c1.jsonl"
  printf '{"type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"add the flag"}]}}\n' >> "$d/rollout-2026-10-01T10-00-00-c1.jsonl"
}

# fa_three: fa_home plus, for each harness, one session of /p/app changed
# today whose prompt says "export" and one changed 30 days ago that does not.
# The Claude s1 has its own title and the Antigravity a1 a stored one.
fa_three() {
  fa_home
  local old; old="$(python3 -c 'import time; print(time.time()-30*86400)')"
  printf '{"type":"ai-title","aiTitle":"Export fix"}\n' >> "$HOME/.claude/projects/-p-app/s1.jsonl"
  local f="$HOME/.claude/projects/-p-app/s2.jsonl"
  printf '{"type":"user","message":{"role":"user","content":"tidy the docs"},"timestamp":"2026-10-01T10:00:00Z","cwd":"/p/app","sessionId":"s2"}\n' > "$f"
  python3 -c 'import os,sys; t=float(sys.argv[2]); os.utime(sys.argv[1],(t,t))' "$f" "$old"
  f="$HOME/.codex/sessions/$(date +%Y/%m/%d)/rollout-2026-10-01T10-00-00-c1.jsonl"
  printf '{"type":"session_meta","payload":{"id":"c1","cwd":"/p/app","timestamp":"2026-10-01T10:00:00Z","source":"cli"}}\n' > "$f"
  printf '{"type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"add the export flag"}]}}\n' >> "$f"
  local d="$HOME/.codex/sessions/$(days_ago 30 | tr - /)"; mkdir -p "$d"
  f="$d/rollout-2026-09-01T10-00-00-c2.jsonl"
  printf '{"type":"session_meta","payload":{"id":"c2","cwd":"/p/app","timestamp":"2026-09-01T10:00:00Z","source":"cli"}}\n' > "$f"
  printf '{"type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"tidy the readme"}]}}\n' >> "$f"
  python3 -c 'import os,sys; t=float(sys.argv[2]); os.utime(sys.argv[1],(t,t))' "$f" "$old"
  agy_chat "$HOME/.gemini/antigravity-cli/conversations/a1.db" /p/app "export the orders" "done" 0 "Orders export"
  agy_chat "$HOME/.gemini/antigravity-cli/conversations/a2.db" /p/app "tidy notes" "ok" 30
}

# fa_fake <find source>: a copy of the sessions folder at $T/sessions with one
# more harness, `fake`, whose adapter defines `find(scope, query)` with this
# source.
fa_fake() {
  cp -R "$here/../../core/sessions" "$T/sessions"; mkdir -p "$T/sessions/fake"
  {
    cat <<'EOF'
import os, sys, time
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(here))
import adapter_lib as lib
EOF
    printf '%s\n' "$1"
    printf '%s\n' 'HARNESS = lib.Harness(name="fake", label="Fake", data=[here], find=find, extractor="", extract_flags=())'
  } > "$T/sessions/fake/adapter.py"
}

# days_ago <n>: the local date n days back, YYYY-MM-DD.
days_ago() { python3 -c 'import datetime as d,sys; print(d.date.today()-d.timedelta(days=int(sys.argv[1])))' "$1"; }

# harnesses: each harness as `<harness> <installed> <ids of its rows>`, one per line.
harnesses() {
  printf '%s' "$out" | jq -r '.sessions as $s | .harnesses[] | .harness as $h
    | [$h, (.installed | tostring)] + [$s[] | select(.harness == $h) | .id] | join(" ")'
}

t_fa_lists_harnesses() {
  # Given: a Claude session and a Codex rollout of /p/app, no Antigravity
  fa_home
  # When
  run python3 "$S" --root /p/app
  # Then
  eq harnesses "antigravity false
claude true s1
codex true c1" "$(harnesses)"
}

t_fa_window() {
  # Given: s1 changed today, s2 changed 30 days ago
  fa_home
  local f="$HOME/.claude/projects/-p-app/s2.jsonl"
  printf '{"type":"user","message":{"role":"user","content":"tidy the docs"},"timestamp":"2026-10-01T10:00:00Z","cwd":"/p/app","sessionId":"s2"}\n' > "$f"
  python3 -c 'import os,sys,time; t=time.time()-30*86400; os.utime(sys.argv[1],(t,t))' "$f"
  # When
  run python3 "$S" --root /p/app --since "$(days_ago 7)"
  # Then
  eq claude "claude true s1" "$(harnesses | grep '^claude ')"
}

t_fa_shared_shape() {
  # Given: two sessions per harness; s1 and c1 are the sessions the command runs in
  fa_three
  # When
  CLAUDE_CODE_SESSION_ID=s1 CODEX_THREAD_ID=c1 run python3 "$S" --root /p/app
  # Then
  eq rows "antigravity|a1|Orders export|false|1|export the orders|/p/app|0
antigravity|a2|tidy notes|false|1|tidy notes|/p/app|0
claude|s1|Export fix|true|1|fix the export|/p/app|0
claude|s2|tidy the docs|false|1|tidy the docs|/p/app|0
codex|c1|add the export flag|true|1|add the export flag|/p/app|0
codex|c2|tidy the readme|false|1|tidy the readme|/p/app|0" "$(printf '%s' "$out" | jq -r '.sessions[] | [.harness, .id, .title, .current, .prompts, .first_prompt, .cwd, .score] | map(tostring) | join("|")')"
}

t_fa_until() {
  # Given: per harness, one session changed today and one 30 days ago
  fa_three
  # When
  run python3 "$S" --root /p/app --until "$(days_ago 7)"
  # Then
  eq harnesses "antigravity true a2
claude true s2
codex true c2" "$(harnesses)"
}

t_fa_query() {
  # Given: per harness, one session whose prompt says "export" and one that does not
  fa_three
  # When
  run python3 "$S" --root /p/app --query export
  # Then
  eq harnesses "antigravity true a1
claude true s1
codex true c1" "$(harnesses)"
}

t_fa_bad_lines() {
  # Given: a Claude log and a Codex rollout, each with a bad middle line and a half-written last line
  fa_home
  {
    printf '{"type":"user","message":{"role":"user","content":"fix the export"},"timestamp":"2026-10-01T10:00:00Z","cwd":"/p/app","sessionId":"s1"}\n'
    printf '{bad\n'
    printf '{"type":"assistant","message":{"role":"assistant","content":"done"}}\n'
    printf '{"type":"user","mess'
  } > "$HOME/.claude/projects/-p-app/s1.jsonl"
  local f="$HOME/.codex/sessions/$(date +%Y/%m/%d)/rollout-2026-10-01T10-00-00-c1.jsonl"
  {
    printf '{"type":"session_meta","payload":{"id":"c1","cwd":"/p/app","timestamp":"2026-10-01T10:00:00Z","source":"cli"}}\n'
    printf '{"type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"add the flag"}]}}\n'
    printf '{bad\n'
    printf '{"type":"response_item","pay'
  } > "$f"
  # When
  run python3 "$S" --root /p/app
  # Then
  eq notes 'claude ["1 line skipped: not JSON"]
codex ["1 line skipped: not JSON"]' "$(printf '%s' "$out" | jq -r '.sessions[] | "\(.harness) \(.notes)"')"
}

t_fa_title_db_unreadable() {
  # Given: an Antigravity chat with a stored title, then a title database that is not SQLite
  fa_home
  agy_chat "$HOME/.gemini/antigravity-cli/conversations/a1.db" /p/app "export the orders" "done" 0 "Orders export"
  printf 'garbage not sqlite at all, long enough to be a header .............................................' > "$HOME/.gemini/antigravity-cli/conversation_summaries.db"
  # When
  run python3 "$S" --root /p/app
  # Then
  eq antigravity 'export the orders ["title database unreadable: file is not a database"]' "$(printf '%s' "$out" | jq -r '.sessions[] | select(.harness == "antigravity") | "\(.title) \(.notes)"')"
}

t_fa_names_no_adapter_harness() {
  # Given: OpenCode's database, changed today
  fa_home; mkdir -p "$HOME/.local/share/opencode"; : > "$HOME/.local/share/opencode/opencode.db"
  # When
  run python3 "$S" --root /p/app --since "$(date +%F)"
  # Then
  has unread '"line": "found OpenCode sessions, cannot read them yet"' "$out"
}

t_fa_finder_runs_once() {
  # Given: a fake harness whose find counts its runs
  fa_home
  fa_fake 'def find(scope, query):
    open(os.path.join(here, "runs"), "a").write("run\n")
    return [lib.session_row("fake", id="f1", cwd="/p/app", title="hi", first_prompt="hi", prompts=1, score=0,
                            path=os.path.join(here, "f1"), size=0, subagents=[], active=time.time(), current=False)]'
  # When
  run python3 "$T/sessions/find_all.py" --root /p/app
  # Then
  eq runs "1 fake true f1" "$(wc -l < "$T/sessions/fake/runs" | tr -d ' ') $(harnesses | grep '^fake ')"
}

t_fa_failed_harness() {
  # Given: a fake harness whose find fails, and a Claude session
  fa_home
  fa_fake 'def find(scope, query):
    raise RuntimeError("boom")'
  # When
  run python3 "$T/sessions/find_all.py" --root /p/app
  # Then
  eq result '0 {"harness":"fake","label":"Fake","installed":true,"error":"fake finder failed: RuntimeError: boom"} claude true s1' "$code $(printf '%s' "$out" | jq -c '.harnesses[] | select(.harness == "fake")') $(harnesses | grep '^claude ')"
}

t_fa_other_io_encoding() {
  # Given: a Claude session whose prompt has an é and an emoji, a Codex rollout, and a Latin-1 PYTHONIOENCODING
  fa_home
  printf '{"type":"user","message":{"role":"user","content":"export café 🚀"},"timestamp":"2026-10-01T10:00:00Z","cwd":"/p/app","sessionId":"s1"}\n' > "$HOME/.claude/projects/-p-app/s1.jsonl"
  # When
  PYTHONIOENCODING=latin-1 run python3 "$S" --root /p/app
  # Then
  eq "non-ASCII bytes" "" "$(LC_ALL=C tr -d '\000-\177' < "$T/out")"
  eq rows "export café 🚀 codex" "$(jq -r '.sessions | "\(.[0].first_prompt) \(.[1].harness)"' "$T/out")"
}

t_fa_unreadable_claude() {
  # Given: s1, and s2 that cannot be opened
  fa_home
  local f="$HOME/.claude/projects/-p-app/s2.jsonl"
  printf '{"type":"user","message":{"role":"user","content":"export the csv"},"timestamp":"2026-10-01T10:00:00Z","cwd":"/p/app","sessionId":"s2"}\n' > "$f"
  chmod 000 "$f"
  # When
  run python3 "$S" --root /p/app
  # Then
  eq claude "s1 false
null true" "$(printf '%s' "$out" | jq -r '.sessions[] | select(.harness == "claude") | "\(.id) \(.unreadable != null)"')"
}

t_fa_unreadable_codex() {
  # Given: c1, and c2 that cannot be opened
  fa_home
  local f="$HOME/.codex/sessions/$(date +%Y/%m/%d)/rollout-2026-10-01T10-00-00-c2.jsonl"
  printf '{"type":"session_meta","payload":{"id":"c2","cwd":"/p/app","timestamp":"2026-10-01T10:00:00Z","source":"cli"}}\n' > "$f"
  chmod 000 "$f"
  # When
  run python3 "$S" --root /p/app
  # Then
  eq codex "c1 false
null true" "$(printf '%s' "$out" | jq -r '.sessions[] | select(.harness == "codex") | "\(.id) \(.unreadable != null)"')"
}

t_fa_empty_harness() {
  # Given: sessions for /p/app only
  fa_home
  # When
  run python3 "$S" --root /p/other
  # Then
  eq claude '[{"harness":"claude","label":"Claude Code","installed":true},0]' "$(printf '%s' "$out" | jq -c '[(.harnesses[] | select(.harness == "claude")), ([.sessions[] | select(.harness == "claude")] | length)]')"
}

t_fa_other_harness_marker() {
  # Given: a Claude prompt that starts with a Codex marker, and a Codex prompt that starts with a Claude one
  fa_home
  printf '{"type":"user","message":{"role":"user","content":"<environment_context>fix the export"},"timestamp":"2026-10-01T10:00:00Z","cwd":"/p/app","sessionId":"s1"}\n' > "$HOME/.claude/projects/-p-app/s1.jsonl"
  local f="$HOME/.codex/sessions/$(date +%Y/%m/%d)/rollout-2026-10-01T10-00-00-c1.jsonl"
  printf '{"type":"session_meta","payload":{"id":"c1","cwd":"/p/app","timestamp":"2026-10-01T10:00:00Z","source":"cli"}}\n' > "$f"
  printf '{"type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"<bash-input>add the flag"}]}}\n' >> "$f"
  # When
  run python3 "$S" --root /p/app
  # Then
  eq prompts "claude 1
codex 1" "$(printf '%s' "$out" | jq -r '.sessions[] | "\(.harness) \(.prompts)"')"
}

cases=(
  "find-all lists an unreadable Claude session as an unreadable row|t_fa_unreadable_claude"
  "find-all keeps a prompt that only another harness's marker matches|t_fa_other_harness_marker"
  "find-all gives no row and no error for a harness with no sessions here|t_fa_empty_harness"
  "find-all lists an unreadable Codex rollout as an unreadable row|t_fa_unreadable_codex"
  "find-all lists every harness and its sessions|t_fa_lists_harnesses"
  "find-all keeps to the window|t_fa_window"
  "find-all gives each harness's rows in the shared shape|t_fa_shared_shape"
  "find-all keeps to an until date in every harness|t_fa_until"
  "find-all keeps the rows a query matches in every harness|t_fa_query"
  "find-all counts the lines it skips as not JSON|t_fa_bad_lines"
  "find-all notes an Antigravity title database it cannot read|t_fa_title_db_unreadable"
  "find-all names a harness with data and no adapter|t_fa_names_no_adapter_harness"
  "find-all runs each harness's finder once|t_fa_finder_runs_once"
  "find-all keeps a failed harness's error and lists the rest|t_fa_failed_harness"
  "find-all reads and writes every character under a Latin-1 PYTHONIOENCODING|t_fa_other_io_encoding"
)
