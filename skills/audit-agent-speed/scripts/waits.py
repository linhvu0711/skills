#!/usr/bin/env python3
"""How long the agents of past sessions waited for each tool call.

Every installed harness's sessions in the scope are read through its adapter's
waits(path), with their helper agents' logs. A wait is the time from a call to
its result in the log, the most its command can have run. A command
run in the background counts only until the harness hands it back.

    waits.py --root R... | --all-projects  [--since D] [--until D]

--since defaults to 30 days before today. Prints one JSON object:

- "since", "until", and, as find_all.py gives them, "harnesses" and "unread".
- "sessions" and "logs": how many called a tool in the span, a helper's log
  counting as a log. "unreadable": [{"path", "why"}], the logs that could not be.
- "waited_s": the seconds an agent stood still for a shell command, calls side
  by side in one log counted once, added up over the logs.
- "tools": per tool, "count", "total_s", "median_s", and "slowest_s".
- "commands": per program a shell command ran, as programs.py names it, the
  same numbers with "sessions" and the three slowest as "examples", each with
  "at", its local start time. "alone", "quiet", and "busy" are each a "count"
  and a "median_s": the calls that overlapped no other call in their log, the
  calls with no long command of another agent at the same time, and the calls
  with one over half their time. The 40 with the most wait are here;
  "more_commands" counts the rest.
- "repeats": the commands one session ran again in one folder, by "again_s",
  the wait of every run after a session's first. 20 at most.
- "limits": per "kind", memory, disk, or processes, the failed calls whose
  error names that limit, with three "examples".

Agents of every project share the machine, so the calls of every project count
for "quiet" and "busy", and for nothing else.
"""

import argparse
import bisect
import datetime as dt
import itertools
import multiprocessing
import os
import re
import statistics
import sys
from collections import defaultdict
from typing import NamedTuple

HERE = os.path.dirname(os.path.realpath(__file__))
SESSIONS = os.path.join(HERE, "..", "..", "..", "core", "sessions")
sys.path[:0] = [HERE, SESSIONS]
import adapter_lib as lib  # noqa: E402  # adapter_lib imports only after the sys.path line above
from programs import WAIT_LOOP, program  # noqa: E402  # as above: `python3 -I` leaves this folder off

find_all = lib.load("find_all", os.path.join(SESSIONS, "find_all.py"))

WINDOW_DAYS = 30
LONG = 10  # seconds; a shorter command slows nobody down for long
TOP_COMMANDS, TOP_REPEATS, EXAMPLES, COMMAND_CHARS = 40, 20, 3, 300
LIMITS = {
    "memory": re.compile(r"exit(?:ed)?(?: with)?[ _]code\"?:? ?137\b|OOMKilled|out of memory|cannot allocate memory", re.I),
    "disk": re.compile(r"ENOSPC|EDQUOT|no space left on device|disk quota exceeded", re.I),
    "processes": re.compile(r"EMFILE|too many open files|resource temporarily unavailable", re.I),
}


class Call(NamedTuple):
    """One finished tool call; program, command, and folder are empty for a tool that is no shell."""

    tool: str
    program: str
    command: str
    folder: str
    spans: list
    limits: list

    @property
    def start(self) -> float:
        return self.spans[0][0]

    @property
    def end(self) -> float:
        return self.spans[-1][1]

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
    return path, [Call(w.tool, program(w.command) if w.command else "", w.command, w.folder, w.spans,
                       [kind for kind, sign in LIMITS.items() if sign.search(w.error)]) for w in waits], ""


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


def alone_in(calls: list[Call]) -> set[int]:
    """The ids of the calls of one log that overlap no other call in it."""
    ordered = sorted(calls, key=lambda c: c.start)
    before = itertools.accumulate((c.end for c in ordered), max, initial=float("-inf"))
    after = [c.start for c in ordered[1:]] + [float("inf")]
    return {id(c) for c, last, following in zip(ordered, before, after) if c.start >= last and c.end <= following}


class LongCalls:
    """The long commands of every log, to ask what ran beside a call."""

    def __init__(self, by_log: dict[str, list[Call]]):
        self.rows = sorted((c.start, c.end, log) for log, calls in by_log.items() for c in calls
                           if c.command and c.program != WAIT_LOOP and c.seconds >= LONG)
        self.starts = [start for start, _, _ in self.rows]
        self.reached = list(itertools.accumulate((end for _, end, _ in self.rows), max))

    def beside(self, call: Call, log: str) -> str:
        """`busy` when a long command of another log ran for half of the call
        or more, `quiet` when none ran, and "" between the two."""
        most, i = 0.0, bisect.bisect_left(self.starts, call.end) - 1
        while i >= 0 and self.reached[i] > call.start:
            start, end, other = self.rows[i]
            if other != log:
                most = max(most, min(end, call.end) - max(start, call.start))
            i -= 1
        return "quiet" if most <= 0 else "busy" if most * 2 >= call.end - call.start else ""


def numbers(seconds: list[float]) -> dict:
    return {"count": len(seconds), "total_s": round(sum(seconds), 1), "median_s": round(statistics.median(seconds), 1),
            "slowest_s": round(max(seconds), 1)}


def part(seconds: list[float]) -> dict:
    return {"count": len(seconds), "median_s": round(statistics.median(seconds), 1) if seconds else None}


def example(call: Call, log: str) -> dict:
    return {"command": call.command[:COMMAND_CHARS], "folder": call.folder, "at": dt.datetime.fromtimestamp(call.start).isoformat(" ", "seconds"),
            "seconds": round(call.seconds, 1), "log": log}


def report(by_log: dict[str, list[Call]], session: dict[str, str], everyone: dict[str, list[Call]]) -> dict:
    """The numbers of the logs in scope, with everyone's calls beside them."""
    tools, programs, runs, limits = (defaultdict(list) for _ in range(4))
    alone, long_calls = set(), LongCalls(everyone)
    for log, calls in by_log.items():
        alone |= alone_in(calls)
        for c in calls:
            tools[c.tool].append(c.seconds)
            for kind in c.limits:
                limits[kind].append((c, log))
            if c.command:
                programs[c.program].append((c, log))
                runs[c.command, c.folder, session[log]].append(c)

    commands = []
    for name, ran in programs.items():
        beside = defaultdict(list)
        for c, log in ran:
            beside[long_calls.beside(c, log)].append(c.seconds)
        slowest = sorted(ran, key=lambda r: -r[0].seconds)[:EXAMPLES]
        commands.append({"command": name, **numbers([c.seconds for c, _ in ran]), "sessions": len({session[log] for _, log in ran}),
                         "alone": part([c.seconds for c, _ in ran if id(c) in alone]),
                         "quiet": part(beside["quiet"]), "busy": part(beside["busy"]),
                         "examples": [example(c, log) for c, log in slowest]})

    again = defaultdict(lambda: {"runs": 0, "sessions": 0, "again_s": 0.0})
    for (command, folder, _), ran in runs.items():
        if len(ran) > 1:
            row = again[command, folder]
            row["runs"] += len(ran)
            row["sessions"] += 1
            row["again_s"] += sum(c.seconds for c in sorted(ran, key=lambda c: c.start)[1:])
    repeats = sorted(again.items(), key=lambda r: -r[1]["again_s"])[:TOP_REPEATS]

    commands.sort(key=lambda g: -g["total_s"])
    return {
        "waited_s": round(sum(joined([s for c in calls if c.command for s in c.spans]) for calls in by_log.values()), 1),
        "tools": sorted(({"tool": t, **numbers(s)} for t, s in tools.items()), key=lambda t: -t["total_s"]),
        "commands": commands[:TOP_COMMANDS],
        "more_commands": len(commands[TOP_COMMANDS:]),
        "repeats": [{"command": command[:COMMAND_CHARS], "folder": folder, **row, "again_s": round(row["again_s"], 1)}
                    for (command, folder), row in repeats],
        "limits": [{"kind": kind, "count": len(hits), "sessions": len({session[log] for _, log in hits}),
                    "examples": [example(c, log) for c, log in hits[:EXAMPLES]]} for kind, hits in limits.items()],
    }


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    lib.scope_args(ap)
    args = ap.parse_args()
    since = args.since or dt.date.today() - dt.timedelta(days=WINDOW_DAYS)
    # A find goes by last activity, so it gets no last day: a session resumed later holds calls of the span.
    found = find_all.collect(lib.Scope(args.root, since), "", [])
    machine = found if args.all_projects else find_all.collect(lib.Scope(None, since), "", [])

    mine = logs_of(found["sessions"])
    read = read_logs(sorted({**logs_of(machine["sessions"]), **mine}))
    span = lib.Scope(None, since, args.until)
    everyone = {path: [c for c in calls if span.in_window(c.start)] for path, (calls, _) in read.items()}
    session = {path: owner for (_, path), owner in mine.items() if everyone[path]}

    lib.print_json({
        "since": since.isoformat(),
        "until": args.until.isoformat() if args.until else None,
        "harnesses": found["harnesses"],
        "unread": found["unread"],
        "sessions": len(set(session.values())),
        "logs": len(session),
        "unreadable": [{"path": r["path"], "why": r["unreadable"]} for r in found["sessions"] if r.get("unreadable")]
        + [{"path": path, "why": read[path][1]} for _, path in mine if read[path][1]],
        **report({path: everyone[path] for path in session}, session, everyone),
    })


if __name__ == "__main__":
    main()
