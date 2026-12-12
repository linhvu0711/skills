"""What one Codex rollout shows it used, per ../adapter_lib.py's Uses.

Codex opens files through the shell, so each shell command is kept with the
folder it ran in: a function_call's `workdir`, else the session's cwd. Since
Codex 0.150 shell calls can come wrapped in an `exec` custom_tool_call, which
calls.py, next to this file, reads. A user message that names `$<skill>` runs
that skill.
"""

import os
import re
import sys

here = os.path.dirname(os.path.abspath(__file__))
# `python3 -I` leaves the script's folder off sys.path, so the sessions folder goes on it here.
sys.path.insert(0, os.path.dirname(here))
import adapter_lib as lib  # noqa: E402  # adapter_lib imports only after the sys.path line above

rollout_io = lib.load("rollout_io", os.path.join(here, "rollout_io.py"))
chat_log = lib.load("chat_log", os.path.join(here, "..", "chat_log.py"))
call_reader = lib.load(f"{os.path.basename(here)}_calls", os.path.join(here, "calls.py"))
markers = lib.load("codex_markers", os.path.join(here, "markers.py"))

SKILL = re.compile(r"(?<![\w$])\$([a-z0-9][a-z0-9-]*)")


def _command(args, cwd: str):
    """The (command, folder) of a shell call's keys, or None."""
    if not args:
        return None
    cmd = args.get("cmd", args.get("command"))
    if isinstance(cmd, list):
        cmd = " ".join(map(str, cmd))
    if not isinstance(cmd, str) or not cmd:
        return None
    return cmd, args.get("workdir") or cwd


def uses(path: str) -> lib.Uses:
    out = lib.Uses([], [], set())
    cwd = ""
    with rollout_io.open_rollout(path) as h:
        for o in chat_log.Rows(h):
            if not isinstance(o, dict):
                continue
            p = o.get("payload") or {}
            if o.get("type") == "session_meta":
                cwd = p.get("cwd") or cwd
                continue
            if o.get("type") != "response_item":
                continue
            if p.get("type") == "message" and p.get("role") == "user":
                text = chat_log.text_of(p.get("content"))
                if not lib.injected(text, markers.INJECTED):
                    out.skills |= set(SKILL.findall(text))
                continue
            calls = []
            if p.get("type") == "function_call":
                calls = [_command(call_reader.arguments(p.get("arguments")), cwd)]
            elif p.get("type") == "custom_tool_call" and p.get("name") == "exec":
                calls = [_command(c.args, cwd) for c in call_reader.wrapped_calls(p.get("input")) if c.name == "exec_command" and c.args]
            out.commands += [c for c in calls if c]
    return out
