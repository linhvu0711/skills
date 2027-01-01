#!/usr/bin/env python3
"""How long the agents of past sessions waited for each tool call.

Every installed harness's sessions in the scope are read through its adapter's
waits(path), with their helper agents' logs. A wait is the time from a call to
its result in the log, the most its command can have run.

    waits.py --root R... | --all-projects  [--since D] [--until D]

--since defaults to 30 days before today. Prints one JSON object:

- "since", "until", and, as find_all.py gives them, "harnesses" and "unread".
- "sessions" and "logs": how many were read, a helper's log counting as a log.
  "unreadable": [{"path", "why"}], the logs that could not be.
- "waited_s": the seconds an agent stood still for a shell command, calls side
  by side in one log counted once, added up over the logs.
- "tools": per tool, "count", "total_s", "median_s", and "slowest_s".
- "commands": per program a shell command ran, as programs.py names it, the
  same numbers with "sessions" and the three slowest as "examples". The 40 with
  the most wait are here; "more_commands" counts the rest.
"""

import argparse
import datetime as dt
import multiprocessing
import os
import statistics
import sys
from collections import defaultdict
from typing import NamedTuple

HERE = os.path.dirname(os.path.realpath(__file__))
SESSIONS = os.path.join(HERE, "..", "..", "..", "core", "sessions")
sys.path[:0] = [HERE, SESSIONS]
import adapter_lib as lib  # noqa: E402  # adapter_lib imports only after the sys.path line above
from programs import program  # noqa: E402  # as above: `python3 -I` leaves this folder off

find_all = lib.load("find_all", os.path.join(SESSIONS, "find_all.py"))

WINDOW_DAYS = 30
TOP_COMMANDS, EXAMPLES, COMMAND_CHARS = 40, 3, 300


class Call(NamedTuple):
    """One finished tool call; program, command, and folder are empty for a tool that is no shell."""

    tool: str
    program: str
    command: str
    folder: str
    spans: list

    @property
    def start(self) -> float:
        return self.spans[0][0]

    @property
    def seconds(self) -> float:
        return sum(end - start for start, end in self.spans)


def read_log(log: tuple[str, str]) -> tuple[str, list[Call], str]:
    """The calls of one (harness, path), or why it could not be read."""
    harness, path = log
    try:
        waits = next(h for h in find_all.adapters() if h.name == harness).waits(path)
    except Exception as e:
        # One log a harness cannot read must not lose the others.
        return path, [], f"{type(e).__name__}: {e}"
    return path, [Call(w.tool, program(w.command) if w.command else "", w.command, w.folder, w.spans) for w in waits], ""


def logs_of(rows: list[dict]) -> dict[tuple[str, str], str]:
    """Each log of the sessions that could be read, with its session's path."""
    return {(r["harness"], log): r["path"] for r in rows if not r.get("unreadable") for log in [r["path"], *r["subagents"]]}


def read_logs(logs: list[tuple[str, str]]) -> dict[str, tuple[list[Call], str]]:
    # One core stays free for the agents at work, and more than four wait on the disk.
    workers = max(1, min(4, (os.cpu_count() or 1) - 1))
    with multiprocessing.Pool(workers) as pool:
        return {path: (calls, why) for path, calls, why in pool.imap_unordered(read_log, logs, chunksize=8)}


def joined(spans: list) -> float:
    """The seconds the spans cover, with an overlap counted once."""
    total, reached = 0.0, float("-inf")
    for start, end in sorted(spans):
        total += max(0.0, end - max(start, reached))
        reached = max(reached, end)
    return total


def numbers(seconds: list[float]) -> dict:
    return {"count": len(seconds), "total_s": round(sum(seconds), 1), "median_s": round(statistics.median(seconds), 1),
            "slowest_s": round(max(seconds), 1)}


def example(call: Call, log: str) -> dict:
    return {"command": call.command[:COMMAND_CHARS], "folder": call.folder, "seconds": round(call.seconds, 1), "log": log}


def report(by_log: dict[str, list[Call]], session: dict[str, str]) -> dict:
    """The numbers of the logs in scope."""
    tools, programs = defaultdict(list), defaultdict(list)
    for log, calls in by_log.items():
        for c in calls:
            tools[c.tool].append(c.seconds)
            if c.command:
                programs[c.program].append((c, log))

    commands = []
    for name, ran in programs.items():
        slowest = sorted(ran, key=lambda r: -r[0].seconds)[:EXAMPLES]
        commands.append({"command": name, **numbers([c.seconds for c, _ in ran]), "sessions": len({session[log] for _, log in ran}),
                         "examples": [example(c, log) for c, log in slowest]})

    commands.sort(key=lambda g: -g["total_s"])
    return {
        "waited_s": round(sum(joined([s for c in calls if c.command for s in c.spans]) for calls in by_log.values()), 1),
        "tools": sorted(({"tool": t, **numbers(s)} for t, s in tools.items()), key=lambda t: -t["total_s"]),
        "commands": commands[:TOP_COMMANDS],
        "more_commands": len(commands[TOP_COMMANDS:]),
    }


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    lib.scope_args(ap)
    args = ap.parse_args()
    since = args.since or dt.date.today() - dt.timedelta(days=WINDOW_DAYS)
    scope = lib.Scope(args.root, since, args.until)
    found = find_all.collect(scope, "", [])
    mine = logs_of(found["sessions"])
    read = read_logs(sorted(mine))
    # A session counts by its last activity, so a long one holds calls from before the first day.
    calls = {path: [c for c in waited if scope.in_window(c.start)] for path, (waited, _) in read.items()}
    session = {path: owner for (_, path), owner in mine.items() if not read[path][1]}

    lib.print_json({
        "since": since.isoformat(),
        "until": args.until.isoformat() if args.until else None,
        "harnesses": found["harnesses"],
        "unread": found["unread"],
        "sessions": len(set(session.values())),
        "logs": len(session),
        "unreadable": [{"path": r["path"], "why": r["unreadable"]} for r in found["sessions"] if r.get("unreadable")]
        + [{"path": path, "why": read[path][1]} for _, path in mine if read[path][1]],
        **report({path: calls[path] for path in session}, session),
    })


if __name__ == "__main__":
    main()
