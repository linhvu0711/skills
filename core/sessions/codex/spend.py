"""What one Codex rollout spent, per ../adapter_lib.py's Spend.

A token_count event closes each model request. Codex writes some of them twice,
so one whose running total did not move is skipped. Its input count holds the
cached and the written tokens too. A tool call's output comes before the
token_count of the request that made the call, so the next request, which is
the first to carry it, is counted from the call.
"""

import os

import adapter_lib as lib

here = os.path.dirname(os.path.abspath(__file__))
chat_log = lib.load("chat_log", os.path.join(here, "..", "chat_log.py"))
call_reader = lib.load(f"{os.path.basename(here)}_calls", os.path.join(here, "calls.py"))
use = lib.load(f"{os.path.basename(here)}_uses", os.path.join(here, "uses.py"))


def _request(when: str, total: int, used: dict, turn: dict) -> lib.Request:
    read, written = used.get("cached_input_tokens") or 0, used.get("cache_write_input_tokens") or 0
    return lib.Request(f"{when} {total}", lib.epoch(when), turn.get("model") or "", turn.get("effort") or "",
                       (used.get("input_tokens") or 0) - read - written, written, 0, read, used.get("output_tokens") or 0)


def _helper(meta: dict) -> str:
    source = meta.get("source")
    sub = source.get("subagent") if isinstance(source, dict) else None
    spawn = sub.get("thread_spawn") if isinstance(sub, dict) else None
    return (spawn or {}).get("agent_role") or ""


def spend(path: str) -> lib.Spend:
    out = lib.Spend([], [], [], "", False, [])
    first, turn, total, called, replied = None, {}, None, {}, False
    for kind, p, when, cwd in use.records(path, out.notes):
        if kind == "session_meta" and first is None:
            first = p
            out.helper, out.in_t3 = _helper(p), p.get("originator") == "T3 Code"
        elif kind == "turn_context":
            turn = p
        elif kind == "event_msg" and p.get("type") == "token_count":
            info = p.get("info") or {}
            now, used = (info.get("total_token_usage") or {}).get("total_tokens"), info.get("last_token_usage")
            if when and used and now != total:
                total = now
                out.requests.append(_request(when, now, used, turn))
        elif kind == "response_item":
            replied = replied or p.get("role") == "assistant"
            out.skills += [(len(out.requests), name) for name in use.skill_starts(p)]
            if calls := call_reader.calls(p):
                # One output answers all the calls an `exec` wraps; the first shell command names it.
                shells = [ran[0] for c in calls if (ran := call_reader.shell_command(c, cwd))]
                called[p.get("call_id")] = len(out.requests) + 1, calls[0].name, shells[0] if shells else ""
            elif p.get("call_id") in called and p.get("output"):
                out.outputs.append(lib.Output(*called.pop(p["call_id"]), len(chat_log.text_of(p["output"]))))
    if replied and not any(q.held or q.output for q in out.requests):
        out.notes.append(lib.NO_COUNTS)
    return out
