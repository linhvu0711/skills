"""Read every log of many sessions at once, for the reports over past sessions.

A session has its own log and one per helper agent. ``read_all`` reads each of
them once with the caller's own function, over a few processes, and goes on past
a log that cannot be read. ``unreadable`` lists those.
"""

from __future__ import annotations

import functools
import multiprocessing
import os
from typing import Any, Callable, NamedTuple

import adapter_lib as lib

find_all = lib.load("find_all", os.path.join(os.path.dirname(os.path.abspath(__file__)), "find_all.py"))


class Log(NamedTuple):
    """One log: its harness, its path, its session's path, and what the
    caller's function gave, or why it could not be read."""

    harness: str
    path: str
    session: str
    value: Any
    why: str


def _read_one(read: Callable, log: tuple[str, str]) -> tuple[Any, str]:
    harness, path = log
    try:
        return read(next(h for h in find_all.adapters() if h.name == harness), path), ""
    except Exception as e:
        # One log a harness cannot read must not lose the others.
        return None, f"{type(e).__name__}: {e}"


def read_all(rows: list[dict], read: Callable[[lib.Harness, str], Any]) -> list[Log]:
    """Each log of a find's rows, read once. A session the find could not read
    is a Log with its reason. A log two rows list goes to the later one. read
    runs in another process, so it is a function of a module, not a lambda."""
    session = {(r["harness"], path): r["path"] for r in rows if not r.get("unreadable") for path in [r["path"], *r["subagents"]]}
    bad = {r["path"]: Log(r["harness"], r["path"], r["path"], None, r["unreadable"]) for r in rows if r.get("unreadable")}
    # One core stays free for the agents at work, and more than four wait on the disk.
    workers = max(1, min(4, (os.cpu_count() or 1) - 1))
    with multiprocessing.Pool(workers) as pool:
        values = pool.imap(functools.partial(_read_one, read), session, chunksize=8)
        return [*bad.values(), *(Log(*log, session[log], *value) for log, value in zip(session, values))]


def unreadable(logs: list[Log]) -> list[dict[str, str]]:
    return [{"path": log.path, "why": log.why} for log in logs if log.why]
