"""What one Claude Code session log shows it used, per ../adapter_lib.py's Uses.

A Read opens a file, a Bash call runs a shell command in the record's cwd.
"""

import os
import sys

here = os.path.dirname(os.path.abspath(__file__))
# `python3 -I` leaves the script's folder off sys.path, so the sessions folder goes on it here.
sys.path.insert(0, os.path.dirname(here))
import adapter_lib as lib  # noqa: E402  # adapter_lib imports only after the sys.path line above

chat_log = lib.load("chat_log", os.path.join(here, "..", "chat_log.py"))


def uses(path: str) -> lib.Uses:
    out = lib.Uses([], [], set())
    cwd = ""
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        for r in chat_log.Rows(f):
            if not isinstance(r, dict):
                continue
            cwd = r.get("cwd") or cwd
            content = (r.get("message") or {}).get("content")
            if r.get("type") != "assistant" or not isinstance(content, list):
                continue
            for b in content:
                if not isinstance(b, dict) or b.get("type") != "tool_use":
                    continue
                inp = b.get("input") or {}
                if b.get("name") == "Read" and inp.get("file_path"):
                    out.reads.append(inp["file_path"])
                elif b.get("name") == "Bash" and inp.get("command"):
                    out.commands.append((inp["command"], cwd))
    return out
