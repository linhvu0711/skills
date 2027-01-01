"""What one Claude Code session log shows it used, and how long each tool call
took, per ../adapter_lib.py's Uses and Wait.

A Read opens a file, a Bash call runs a shell command in the record's cwd,
and a Skill call or a typed slash command runs a skill. Each line has its
time: a tool_use block starts a call, and the tool_result block with its id
ends it. A call with no result, as when the user stopped it, has no wait.
"""

import os
import re
from collections.abc import Iterator

import adapter_lib as lib

here = os.path.dirname(os.path.abspath(__file__))
chat_log = lib.load("chat_log", os.path.join(here, "..", "chat_log.py"))

COMMAND = re.compile(r"<command-name>/?([^<\s]+)</command-name>")


def _shell(block: dict, cwd: str) -> tuple[str, str] | None:
    """The (command, folder) of a tool_use that ran a shell command, or None."""
    command = (block.get("input") or {}).get("command")
    return (command, cwd) if block.get("name") == "Bash" and command else None


def _records(path: str) -> Iterator[tuple[dict, str | list | None, str]]:
    """Each record of the log, with its message's content and its cwd, or the
    last one named before it."""
    cwd = ""
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        for r in chat_log.Rows(f):
            if isinstance(r, dict):
                cwd = r.get("cwd") or cwd
                yield r, (r.get("message") or {}).get("content"), cwd


def _blocks(content, kind: str) -> list[dict]:
    """The content's blocks of one type."""
    return [b for b in content if isinstance(b, dict) and b.get("type") == kind] if isinstance(content, list) else []


def uses(path: str) -> lib.Uses:
    out = lib.Uses([], [], set())
    for r, content, cwd in _records(path):
        if r.get("type") == "user":
            out.skills |= {n for n in COMMAND.findall(chat_log.text_of(content)) if ":" not in n}
        if r.get("type") != "assistant":
            continue
        for b in _blocks(content, "tool_use"):
            inp = b.get("input") or {}
            if b.get("name") == "Read" and inp.get("file_path"):
                out.reads.append(inp["file_path"])
            elif ran := _shell(b, cwd):
                out.commands.append(ran)
            elif b.get("name") == "Skill" and inp.get("skill") and ":" not in inp["skill"]:
                out.skills.add(inp["skill"])
    return out


def waits(path: str) -> list[lib.Wait]:
    out, started = [], {}
    for r, content, cwd in _records(path):
        if not r.get("timestamp"):
            continue
        at = lib.epoch(r["timestamp"])
        for b in _blocks(content, "tool_use"):
            started[b.get("id")] = at, lib.Wait(b.get("name") or "", *(_shell(b, cwd) or ("", "")), [])
        for b in _blocks(content, "tool_result"):
            if b.get("tool_use_id") in started:
                start, wait = started.pop(b["tool_use_id"])
                wait.spans.append((start, at))
                wait.error = chat_log.text_of(b.get("content")) if b.get("is_error") else ""
                out.append(wait)
    return out
