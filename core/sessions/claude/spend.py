"""What one Claude Code session log spent, per ../adapter_lib.py's Spend.

A reply is one or more records with the same message id, each with the tokens
of its request; only the last one has the whole output. A helper agent's log
has its name in the .meta.json next to it.
"""

import json
import os

import adapter_lib as lib

here = os.path.dirname(os.path.abspath(__file__))
chat_log = lib.load("chat_log", os.path.join(here, "..", "chat_log.py"))
use = lib.load(f"{os.path.basename(here)}_uses", os.path.join(here, "uses.py"))

NO_MODEL = "<synthetic>"  # a reply Claude Code wrote itself, such as an error


def _request(record: dict, usage: dict) -> lib.Request:
    message = record["message"]
    written = usage.get("cache_creation_input_tokens") or 0
    hour = (usage.get("cache_creation") or {}).get("ephemeral_1h_input_tokens") or 0
    return lib.Request(message["id"], lib.epoch(record["timestamp"]), message.get("model") or "", record.get("effort") or "",
                       usage.get("input_tokens") or 0, written - hour, hour,
                       usage.get("cache_read_input_tokens") or 0, usage.get("output_tokens") or 0)


def _helper(path: str) -> str:
    try:
        with open(path.removesuffix(".jsonl") + ".meta.json", encoding="utf-8") as f:
            return json.load(f).get("agentType") or ""
    except FileNotFoundError:
        return ""


def spend(path: str) -> lib.Spend:
    out = lib.Spend([], [], [], _helper(path), False, [])
    seen, called, replied = {}, {}, False
    for r, content, cwd in use.records(path, out.notes):
        out.in_t3 = out.in_t3 or r.get("entrypoint") == "t3-code"
        message = r.get("message") or {}
        if r.get("type") == "assistant" and message.get("model") != NO_MODEL:
            replied = True
            usage = message.get("usage")
            if usage and message.get("id") in seen:
                request = seen[message["id"]]
                request.output = max(request.output, usage.get("output_tokens") or 0)
            elif usage and message.get("id") and r.get("timestamp"):
                seen[message["id"]] = _request(r, usage)
                out.requests.append(seen[message["id"]])
        out.skills += [(len(out.requests), name) for name in use.skill_starts(r, content)]
        for b in use.blocks(content, "tool_use"):
            called[b.get("id")] = b.get("name") or "", (use.shell(b, cwd) or ("", ""))[0]
        for b in use.blocks(content, "tool_result"):
            if b.get("tool_use_id") in called:
                out.outputs.append(lib.Output(len(out.requests), *called[b["tool_use_id"]], len(chat_log.text_of(b.get("content")))))
    if replied and not any(q.held or q.output for q in out.requests):
        out.notes.append(lib.NO_COUNTS)
    return out
