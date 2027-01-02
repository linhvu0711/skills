"""Read Antigravity chats, as agy 1.5.12 stores them.

Each chat is one SQLite file, `<app data>/conversations/<id>.db`. Its steps
hold protobuf blobs with no schema shipped, so this module reads the wire
format by hand and knows the field paths:

- `steps.step_type` 14 is a user prompt: text at payload field 19 then 2,
  workspaces at 19 then 12, then that message's repeated field 12.
- 15 is an assistant step: its visible text at payload field 20 then 1, absent
  when the step holds only thinking or tool calls.
- 132 is a tool call: the tool's name at payload field 5, then 4, then 2, and
  its JSON args at 5, then 4, then 3, as `read_file` with `{"Path": ...}` or
  `run_command` with `{"CommandLine": ...}`. Other types are skipped.
  What a `run_command` did is a message at 140, then 2, 3, 10, and 3: its
  folder at field 2, its exit code at 3, and its output at 4. The text a call
  gave the model is at 140, then 2, then 1; the rest of the record, such as the
  whole of an edited file, never reached the model.
- `steps.metadata` fields 1, 6, 7, 8, 32 are Timestamps {1: seconds, 2: nanos}.
  In a tool call, 6 is its start and 8 its end. Field 20 then 3 is the idx of
  the model request the step came from, absent for 0.
- `gen_metadata` has one row per model request, all of it under field 1. Its
  tokens are at 1 then 4: paid input at 2, output at 3, cache write at 4, cache
  read at 5, and the reply's id at 11. The model's id is at 1 then 19, at times
  empty, and its name with the effort, as `Gemini Neon (Medium)`, at 1 then 21.
  An older chat has no such table.

`read`, `requests`, `roots`, `folders`, and `locate` are the whole interface;
the adapter, the finder, the extractor, and the spend reader next to this file
use it.
"""

from __future__ import annotations

import dataclasses
import json
import os
import sqlite3
import urllib.parse
from typing import NamedTuple


class Unreadable(Exception):
    """A file in a chats folder that is not an Antigravity chat."""


class Call(NamedTuple):
    """One tool call: its name and args, when it ran in epoch seconds (0.0
    where the chat holds no time), and, for a shell command, the folder it ran
    in and, of one that failed, the exit code and the output."""

    name: str
    args: dict
    start: float
    end: float
    folder: str
    error: str


class Reply(NamedTuple):
    """One model request: its reply's id, when it ran in epoch seconds, the
    model's id, or empty, and its name, and its tokens."""

    id: str
    at: float
    model: str
    name: str
    fresh: int
    write: int
    read: int
    output: int


@dataclasses.dataclass
class Chat:
    id: str
    path: str
    cwd: str
    title: str
    turns: list[tuple[str, str]]  # (role, text), role "user" or "assistant", in step order
    calls: list[Call]  # in step order; args that are not JSON give {}
    first: float  # epoch seconds of the first and last activity
    last: float
    size: int
    notes: list[str]  # what could not be read, such as the title database


def _varint(b: bytes, i: int) -> tuple[int, int]:
    n = shift = 0
    while True:
        if i >= len(b) or shift > 63:
            raise ValueError
        c = b[i]; i += 1
        n |= (c & 0x7F) << shift
        if not c & 0x80:
            return n, i
        shift += 7


def _message(b: bytes | None) -> dict[int, list]:
    """Every value of each field of one protobuf message."""
    out: dict[int, list] = {}
    i = 0
    while b and i < len(b):
        key, i = _varint(b, i)
        num, kind = key >> 3, key & 7
        if num == 0:
            raise ValueError
        if kind == 0:
            value, i = _varint(b, i)
        elif kind in (1, 5):
            size = 8 if kind == 1 else 4
            value, i = b[i:i + size], i + size
        elif kind == 2:
            size, i = _varint(b, i)
            value, i = b[i:i + size], i + size
        else:
            raise ValueError
        if i > len(b):
            raise ValueError
        out.setdefault(num, []).append(value)
    return out


def _first(m: dict[int, list], num: int, default=b""):
    return m.get(num, [default])[0]


def _seconds(blob: bytes) -> float:
    t = _message(blob)
    return _first(t, 1, 0) + _first(t, 2, 0) / 1e9


def _args(raw: bytes) -> dict:
    """A tool call's JSON args, or {} when they are not a JSON object."""
    try:
        args = json.loads(raw.decode("utf-8", "replace"))
    except ValueError:
        return {}
    return args if isinstance(args, dict) else {}


def _call(meta: dict[int, list], payload: dict[int, list]) -> Call | None:
    """The tool call of a type 132 step, or None for a step that names no tool."""
    call = _message(_first(_message(_first(payload, 5)), 4))
    if not _first(call, 2):
        return None
    ran = payload
    for num in (140, 2, 3, 10, 3):
        ran = _message(_first(ran, num))
    code = _first(ran, 3, 0)
    return Call(name=_first(call, 2).decode("utf-8", "replace"), args=_args(_first(call, 3)),
                start=_seconds(_first(meta, 6)), end=_seconds(_first(meta, 8)),
                folder=_first(ran, 2).decode("utf-8", "replace"),
                error=f'exit code {code}\n{_first(ran, 4).decode("utf-8", "replace")}' if code else "")


def _given(payload: dict[int, list]) -> int:
    """The characters a type 132 step gave the model."""
    texts = _message(_first(_message(_first(payload, 140)), 2)).get(1, [])
    return sum(len(text.decode("utf-8", "replace")) for text in texts)


def _prompt(text: str) -> str:
    """The user's own words: T3 wraps a chat's first prompt in its instructions."""
    start, end = "<user_request>\n", "\n</user_request>"
    if start in text and end in text:
        return text.split(start, 1)[1].split(end, 1)[0]
    return text


def _cwd(uris: list[str]) -> str:
    """The first workspace, leaving out the attachments folder T3 adds to each chat."""
    for uri in uris:
        path = urllib.parse.unquote(uri.removeprefix("file://"))
        if not path.rstrip("/").endswith("/.t3/userdata/attachments"):
            return path
    return ""


def _title(path: str, cid: str) -> tuple[str, list[str]]:
    """The chat's stored title, and a note when the title database cannot be read."""
    summaries = os.path.join(os.path.dirname(path), "..", "conversation_summaries.db")
    if not os.path.isfile(summaries):
        return "", []
    try:
        db = sqlite3.connect(f"file:{summaries}?mode=ro", uri=True)
        row = db.execute("select title from conversation_summaries where conversation_id = ?", (cid,)).fetchone()
    except sqlite3.Error as e:
        return "", [f"title database unreadable: {e}"]
    return ((row[0] or "") if row else ""), []


def read(path: str) -> Chat | None:
    """The chat in one file, or None for a chat with no steps."""
    try:
        db = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
        cid = db.execute("select cascade_id from trajectory_meta").fetchone()[0]
        steps = db.execute("select step_type, metadata, step_payload from steps order by idx").fetchall()
    except (sqlite3.Error, TypeError):
        raise Unreadable("not an Antigravity chat")
    if not steps:
        return None
    turns, calls, uris, starts, times = [], [], [], [], []
    try:
        for kind, meta, payload in steps:
            m = _message(meta)
            starts += [_seconds(v) for v in m.get(1, [])]
            times += [_seconds(v) for f in (1, 6, 7, 8, 32) for v in m.get(f, [])]
            p = _message(payload)
            if kind == 14:
                ask = _message(_first(p, 19))
                turns.append(("user", _prompt(_first(ask, 2).decode("utf-8", "replace"))))
                for spaces in ask.get(12, []):
                    uris += [u.decode("utf-8", "replace") for u in _message(spaces).get(12, [])]
            elif kind == 15:
                text = _first(_message(_first(p, 20)), 1)
                if text:
                    turns.append(("assistant", text.decode("utf-8", "replace")))
            elif kind == 132:
                call = _call(m, p)
                if call:
                    calls.append(call)
    except (ValueError, AttributeError, TypeError):
        raise Unreadable("not an Antigravity chat")
    first = min(starts or times or [os.path.getmtime(path)])
    last = max(times or [first])
    title, notes = _title(path, cid)
    return Chat(id=cid, path=path, cwd=_cwd(uris), title=title, turns=turns, calls=calls,
                first=first, last=last, size=os.path.getsize(path), notes=notes)


def requests(path: str) -> tuple[list[Reply], list[tuple[int, Call, int]]]:
    """The model requests of one chat, in order, and each tool call, with the
    index of the first request that carries its output and the characters of
    that output."""
    try:
        db = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
        steps = db.execute("select step_type, metadata, step_payload from steps order by idx").fetchall()
        kept = db.execute("select 1 from sqlite_master where name = 'gen_metadata'").fetchone()
        rows = db.execute("select idx, data from gen_metadata order by idx").fetchall() if kept else []
        place = {idx: n for n, (idx, _) in enumerate(rows)}
        times, calls = {}, []
        for kind, meta, payload in steps:
            m = _message(meta)
            source = _first(m, 20)
            idx = _first(_message(source), 3, 0) if source else None
            if source and (at := _seconds(_first(m, 1))):
                times.setdefault(idx, at)
            p = _message(payload) if kind == 132 else {}
            call = _call(m, p) if p else None
            if call:
                calls.append((place.get(idx, -1) + 1, call, _given(p)))
        replies, at = [], min(times.values(), default=0.0)
        for idx, data in rows:
            reply = _message(_first(_message(data), 1))
            used = _message(_first(reply, 4))
            # A request no step names ran right after the one before it.
            at = times.get(idx, at)
            # A few replies have no id; the file and the idx name them.
            replies.append(Reply((_first(used, 11) or f"{path}:{idx}".encode()).decode("utf-8", "replace"), at,
                                 _first(reply, 19).decode("utf-8", "replace"), _first(reply, 21).decode("utf-8", "replace"),
                                 *(_first(used, num, 0) for num in (2, 4, 5, 3))))
    except (sqlite3.Error, ValueError, AttributeError, TypeError):
        raise Unreadable("not an Antigravity chat")
    return replies, calls


def roots() -> list[str]:
    """Where agy keeps its data, read with no listing: the terminal's chats
    folder, and the folder of the private homes T3 Code runs it in."""
    return [os.path.expanduser("~/.gemini/antigravity-cli/conversations"),
            os.path.expanduser("~/.t3/userdata/providers/antigravity")]


def folders() -> list[str]:
    """Where agy keeps chats: the terminal's app data, then each private home
    T3 Code runs it in."""
    terminal, t3 = roots()
    try:
        homes = sorted(os.listdir(t3))
    except FileNotFoundError:
        homes = []
    found = [os.path.join(t3, h, "antigravity-acp", "conversations") for h in homes]
    return [terminal] + [f for f in found if os.path.isdir(f)]


def locate(arg: str) -> str | None:
    """The chat file a path, an id, or an id prefix names."""
    if os.path.isfile(arg):
        return arg
    for folder in folders():
        try:
            names = sorted(os.listdir(folder))
        except FileNotFoundError:
            continue
        for name in names:
            if name.endswith(".db") and name.startswith(arg):
                return os.path.join(folder, name)
    return None
