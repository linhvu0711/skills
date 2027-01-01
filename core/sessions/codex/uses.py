"""What one Codex rollout shows it used, and how long each tool call took, per
../adapter_lib.py's Uses and Wait.

Codex opens files through the shell, so each shell command is kept with the
folder it ran in: the call's `workdir`, else the session's cwd. calls.py, next
to this file, reads the calls, also the ones an `exec` wraps. A user message
that names `$<skill>` runs that skill.

Each line has its time: a call line starts its calls, and the output line with
its call_id ends them, so each call an `exec` wraps gets the whole span. Codex
hands back what still runs, then looks at it again: a command by its
session_id, with write_stdin, and a whole `exec` by its cell ID, with wait.
Each look is one more span of the same Waits. A session_id counts only when the
command was alone in its call, so it can be no other's.
"""

import os
import re
from collections.abc import Iterator

import adapter_lib as lib

here = os.path.dirname(os.path.abspath(__file__))
rollout_io = lib.load("rollout_io", os.path.join(here, "rollout_io.py"))
chat_log = lib.load("chat_log", os.path.join(here, "..", "chat_log.py"))
call_reader = lib.load(f"{os.path.basename(here)}_calls", os.path.join(here, "calls.py"))
extract_session = lib.load("codex_extract_session", os.path.join(here, "extract_session.py"))
markers = lib.load("codex_markers", os.path.join(here, "markers.py"))

SKILL = re.compile(r"(?<![\w$])\$([a-z0-9][a-z0-9-]*)")
RUNNING = re.compile(r'"session_id":\s*(\d+)|session ID (\d+)')
CELL = re.compile(r"Script running with cell ID (\S+)")
EXIT = re.compile(r'"exit_code":\s*(-?\d+)|exited with code (-?\d+)')


def _items(path: str) -> Iterator[tuple[dict, str, str]]:
    """Each response_item's payload, with its time as written and the folder
    the session was in."""
    cwd = ""
    with rollout_io.open_rollout(path) as h:
        for o in chat_log.Rows(h):
            if not isinstance(o, dict):
                continue
            p = o.get("payload") or {}
            if o.get("type") == "session_meta":
                cwd = p.get("cwd") or cwd
            elif o.get("type") == "response_item":
                yield p, o.get("timestamp") or "", cwd


def uses(path: str) -> lib.Uses:
    out = lib.Uses([], [], set())
    for p, _, cwd in _items(path):
        if p.get("type") == "message" and p.get("role") == "user":
            text = chat_log.text_of(p.get("content"))
            if not lib.injected(text, markers.INJECTED):
                out.skills |= set(SKILL.findall(text))
        out.commands += [ran for c in call_reader.calls(p) if (ran := call_reader.shell_command(c, cwd))]
    return out


def waits(path: str) -> list[lib.Wait]:
    out, started, running = [], {}, {}
    for p, when, cwd in _items(path):
        if not when:
            continue
        at = lib.epoch(when)
        if calls := call_reader.calls(p):
            started[p.get("call_id")] = at, [
                wait for c in calls
                for wait in running.get(call_reader.looks_at(c)) or [lib.Wait(c.name, *(call_reader.shell_command(c, cwd) or ("", "")), [])]]
        elif p.get("type") in ("function_call_output", "custom_tool_call_output") and p.get("call_id") in started:
            start, ended = started.pop(p["call_id"])
            text, failed = extract_session.clean_output(p.get("output"))
            session, code = RUNNING.search(text), EXIT.search(text)
            # clean_output takes off the head line that names the cell.
            cell = CELL.match(chat_log.text_of(p.get("output")))
            for wait in ended:
                if not wait.spans:
                    out.append(wait)
                wait.spans.append((start, at))
                if failed or code and (code[1] or code[2]) != "0":
                    wait.error = text
            if session and not code and len(ended) == 1 and ended[0].command:
                running[f"session {session[1] or session[2]}"] = ended
            if cell:
                running[f"cell {cell[1]}"] = ended
    return out
