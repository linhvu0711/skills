"""Read the tool calls a Codex `exec` custom_tool_call wraps, for the
extractor and the uses reader next to this file.

Since Codex 0.150 the input of an `exec` call is JS that wraps the real tool
calls, one or more, each with an object argument whose keys may be quoted or
not, e.g.
    const r = await tools.exec_command({cmd:"ls",workdir:"..."}); text(r.output);
"""

from __future__ import annotations

import json
import re
from typing import NamedTuple

TOOL_CALL = re.compile(r"tools\.(\w+)\(")
# One `key: "value"`, `key: 'value'`, or `key: `value`` pair of a JS object,
# its key quoted or not.
JS_PAIR = re.compile(
    r'[{,]\s*["\']?(\w+)["\']?\s*:\s*("(?:[^"\\]|\\.)*"|\'(?:[^\'\\]|\\.)*\'|`[^`]*`)'
)
SESSION_ID = re.compile(r"""\bsession_id["']?\s*:\s*(\d+)""")


class Call(NamedTuple):
    """One wrapped call: its tool name, the index just after `tools.<name>(`,
    its `{...}` argument as written or None, and that argument's keys or None."""

    name: str
    end: int
    text: str | None
    args: dict | None


def wrapped_calls(input_text):
    """Each tool call an `exec` input wraps, in order, as a Call. Nothing for
    an input that is not text."""
    if not isinstance(input_text, str):
        return
    pos = 0
    while m := TOOL_CALL.search(input_text, pos):
        text = _object_at(input_text, m.end())
        yield Call(m.group(1), m.end(), text, arguments(text) if text else None)
        pos = m.end() + len(text or "")


def arguments(value):
    """The keys of a call's argument: a dict as it is; a string read as a JSON
    object, else as a JS object literal's string-valued keys; None when
    neither finds a key, or for any other value."""
    if isinstance(value, dict):
        return value
    if not isinstance(value, str):
        return None
    try:
        parsed = json.loads(value)
    except ValueError:
        return _js_object(value) or None
    return parsed if isinstance(parsed, dict) else None


def calls(payload: dict) -> list[Call]:
    """The tool calls a response_item starts: its own, or each one its `exec`
    input wraps. Nothing for an item that starts none."""
    own = payload.get("name") or ""
    if payload.get("type") == "function_call":
        text = payload.get("arguments")
        return [Call(own, 0, text if isinstance(text, str) else None, arguments(text))]
    if payload.get("type") != "custom_tool_call":
        return []
    wrapped = list(wrapped_calls(payload.get("input"))) if own == "exec" else []
    return wrapped or [Call(own, 0, None, None)]


def shell_command(call: Call, cwd: str) -> tuple[str, str] | None:
    """The (command, folder) a call ran, or None when it ran no shell. The
    folder is the call's workdir, else cwd."""
    args = call.args or {}
    command = args.get("cmd", args.get("command"))
    if isinstance(command, list):
        command = " ".join(map(str, command))
    return (command, args.get("workdir") or cwd) if isinstance(command, str) and command else None


def looks_at(call: Call) -> str | None:
    """What a call waits on, a command or an `exec` that still runs, as
    `session <id>` for a write_stdin that types nothing and `cell <id>` for a
    wait. None for any other call."""
    args = call.args or {}
    if call.name == "wait" and "cell_id" in args:
        return f"cell {args['cell_id']}"
    if call.name == "write_stdin" and not args.get("chars") and (found := SESSION_ID.search(call.text or "")):
        return f"session {found[1]}"
    return None


def _js_object(text: str) -> dict:
    """The string-valued keys of a JS object literal."""
    out = {}
    for key, value in JS_PAIR.findall(text):
        out.setdefault(key, _js_string(value))
    return out


def _js_string(value: str) -> str:
    """A quoted JS string's text. One with an escape JSON lacks, as `\\x41`,
    keeps its text as written."""
    inner = value[1:-1]
    if value.startswith("'"):
        # The same string in double quotes, so JSON reads its escapes.
        value = '"' + inner.replace("\\'", "'").replace('"', '\\"') + '"'
    if value.startswith('"'):
        try:
            return json.loads(value)
        except ValueError:
            pass
    return inner


def _object_at(input_text, start):
    """The `{...}` text that starts at start, or None."""
    arg = None
    if start < len(input_text) and input_text[start] == "{":
        depth = 0
        quote = None  # the quote that opened the string we are in, if any
        esc = False
        for i in range(start, len(input_text)):
            ch = input_text[i]
            if quote:
                if esc:
                    esc = False
                elif ch == "\\":
                    esc = True
                elif ch == quote:
                    quote = None
                continue
            if ch in "\"'`":
                quote = ch
            elif ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth == 0:
                    arg = input_text[start:i + 1]
                    break
    return arg
