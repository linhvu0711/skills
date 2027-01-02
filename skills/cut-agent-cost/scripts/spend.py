#!/usr/bin/env python3
"""What the agents of past sessions cost at API prices, and where it went.

Every installed harness's sessions in the scope are read through its adapter's
spend(path), with their helper agents' logs and the runs nobody typed in. Each
model request is priced by prices.py. A request two logs hold, as a copied chat
does, counts once.

    spend.py --root R... | --all-projects  [--since D] [--until D] [--totals]

The days are local ones, both kept: by default today and the 29 before it.
Prints one JSON object. A "usd" is null where nothing could be counted or priced:

- "since", "until", and "total_usd": our count, or T3 Code's for a harness
  with none of ours.
- "harnesses": "harness", "label", "usd", and "t3_usd", T3 Code's own count of
  the whole machine, null with --root.
- "models": "harness", "model", "usd", and "requests".
- "places": "name", `T3 Code` or `outside T3 Code`, and "usd".
- "projects", "skills", and "helpers": "name" and "usd", the biggest first. A
  worktree counts for its main checkout, and a helper agent for the skill that
  started it; "helpers" holds only what helper agents spent.
- "causes": what made the chats costly, as causes.py's docstring says.
- "limits": per window of each plan, "harness", "label", "window", and
  "used_percent", as T3 Code shows them now.
- "not_measured": "what" and "why": a model with no price, a log that could
  not be read, a harness that failed or has no reader, and what a harness's logs
  do not say.

--totals prints only the first four and "not_measured", on one line and with no
project, skill, or path in it, for a machine that reports to another one.
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import sys
from collections import Counter
from collections.abc import Iterable, Iterator

HERE = os.path.dirname(os.path.realpath(__file__))
CORE = os.path.join(HERE, "..", "..", "..", "core")
SESSIONS = os.path.join(CORE, "sessions")
sys.path[:0] = [HERE, SESSIONS, os.path.join(CORE, "subagents")]
import adapter_lib as lib  # noqa: E402  # adapter_lib imports only after the sys.path line above
import read_logs  # noqa: E402  # as above
import causes  # noqa: E402  # as above: `python3 -I` leaves this folder off
import t3_usage  # noqa: E402  # as above
from chats import Chats  # noqa: E402  # as above
from prices import Paid, Prices  # noqa: E402  # as above
from scores import Unread, read_scores  # noqa: E402  # as above

find_all = lib.load("find_all", os.path.join(SESSIONS, "find_all.py"))

WINDOW_DAYS = 30


def spend_of(harness: lib.Harness, path: str) -> lib.Spend:
    return harness.spend(path)


def paid(logs: list[read_logs.Log], span: lib.Scope, prices: Prices) -> Iterator[Paid]:
    """Each request of the span that used tokens, once. A copied chat goes on
    after the one it copies, so the log that ended first keeps the requests both
    hold."""
    seen = set()
    for log in sorted((log for log in logs if log.value.requests), key=lambda log: log.value.requests[-1].at):
        for index, request in enumerate(log.value.requests):
            if request.id not in seen and span.in_window(request.at) and (request.held or request.output):
                yield Paid(log, index, request, prices.cost(request))
            seen.add(request.id)


def add_up(parts: Iterable[tuple]) -> dict:
    """The dollars by name, None for a name with no part that has a price."""
    out = {}
    for name, usd in parts:
        out[name] = out.get(name) if usd is None else (out.get(name) or 0) + usd
    return out


def dollars(usd: float | None) -> float | None:
    return None if usd is None else round(usd, 4)


def biggest(sums: dict) -> list[tuple]:
    return sorted(((name, dollars(usd)) for name, usd in sums.items()), key=lambda row: -(row[1] or 0))


def named(parts: Iterable[tuple]) -> list[dict]:
    return [{"name": name, "usd": usd} for name, usd in biggest(add_up(parts))]


def count(n: int, word: str) -> str:
    return f"{n} {word}{'' if n == 1 else 's'}"


def not_measured(found: dict, logs: list[read_logs.Log], rows: list[Paid], totals: bool) -> list[dict[str, str]]:
    """What could not be counted or priced. With totals no path is in it: what
    a harness or a log says of its error can hold one."""
    label = {h["harness"]: h["label"] for h in found["harnesses"]}
    no_price = Counter(row.request.model for row in rows if row.usd is None)
    notes = Counter((label[log.harness], note) for log in logs if not log.why for note in log.value.notes)
    bad = read_logs.unreadable(logs)
    if totals and bad:
        bad = [{"path": count(len(bad), "log"), "why": "could not be read"}]
    return [
        *({"what": h["label"], "why": "its finder failed" if totals else h["error"]} for h in found["harnesses"] if h.get("error")),
        *({"what": u["harness"], "why": u["line"]} for u in found["unread"]),
        *({"what": model, "why": f"no price for {count(n, 'request')}"} for model, n in no_price.most_common()),
        *({"what": name, "why": f"{note} in {count(n, 'log')}"} for (name, note), n in notes.most_common()),
        *({"what": b["path"], "why": b["why"]} for b in bad),
    ]


def harness_rows(found: dict, ours: dict[str, float | None], t3: t3_usage.Usage) -> list[dict]:
    """Each harness with a log in the span, a cost in T3, or some use of its plan."""
    labels = {**t3.labels, **{h["harness"]: h["label"] for h in found["harnesses"]}}
    planned = [w["harness"] for w in t3.limits if w["used_percent"] > 0]
    return [{"harness": h, "label": labels.get(h, h), "usd": dollars(ours.get(h)), "t3_usd": dollars(t3.usd.get(h))}
            for h in dict.fromkeys([*ours, *t3.usd, *planned])]


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    lib.scope_args(ap)
    ap.add_argument("--totals", action="store_true", help="print only the totals, on one line, with no project, skill, or path")
    args = ap.parse_args()
    until = args.until or dt.date.today()
    since = args.since or until - dt.timedelta(days=WINDOW_DAYS - 1)
    prices = Prices.fetch()
    # A find goes by last activity, so it gets no last day: a session resumed later holds requests of the span.
    found = find_all.collect(lib.Scope(args.root, since, headless=True), "", [])
    span = lib.Scope(None, since, until)
    every = read_logs.read_all(found["sessions"], spend_of)
    # A log with requests but none in the span has nothing to say about it.
    logs = [log for log in every if log.why or not log.value.requests or any(span.in_window(r.at) for r in log.value.requests)]
    rows = list(paid([log for log in logs if not log.why], span, prices))
    # T3 counts the whole machine, so it says nothing about one project.
    t3 = t3_usage.read(since, until) if args.all_projects else t3_usage.Usage({}, {}, [], [])

    silent = {log.harness: None for log in logs if log.why or log.value.notes}
    harnesses = harness_rows(found, {**silent, **add_up((row.log.harness, row.usd) for row in rows)}, t3)
    # A row with no dollars, of a harness whose logs said nothing, is there for its plan alone.
    plan_only = [h for h in harnesses if h["usd"] is None and h["t3_usd"] is None and h["harness"] not in silent]
    requests = Counter((row.log.harness, row.request.model) for row in rows)
    unmeasured = [
        *({"what": h["label"], "why": "its plan shows use, but no cost was found"} for h in plan_only),
        *({"what": "T3 Code's count", "why": why} for why in t3.whys),
        *not_measured(found, logs, rows, args.totals),
    ]
    totals = {
        "since": since.isoformat(),
        "until": until.isoformat(),
        "total_usd": dollars(add_up(("", h["t3_usd"] if h["usd"] is None else h["usd"]) for h in harnesses).get("")),
        "harnesses": harnesses,
        "models": [{"harness": harness, "model": model, "usd": usd, "requests": requests[harness, model]}
                   for (harness, model), usd in biggest(add_up(((row.log.harness, row.request.model), row.usd) for row in rows))],
        "places": named(("T3 Code" if row.log.value.in_t3 else "outside T3 Code", row.usd) for row in rows),
    }
    if args.totals:
        print(json.dumps({**totals, "not_measured": unmeasured}, ensure_ascii=False))
        return

    installed = {h["harness"] for h in found["harnesses"] if h["installed"]}
    chats = Chats(found["sessions"], every, [h for h in find_all.adapters() if h.name in installed])
    try:
        scores = read_scores()
    except Unread as e:
        scores = []
        unmeasured.append({"what": "cheaper models", "why": str(e)})
    lib.print_json({
        **totals,
        "projects": named((chats.project(row.log), row.usd) for row in rows),
        "skills": named((chats.skill(row.log, row.index), row.usd) for row in rows),
        "helpers": named((name, row.usd) for row in rows if (name := chats.helper(row.log))),
        "causes": causes.report(rows, chats, prices, scores),
        "limits": t3.limits,
        "not_measured": unmeasured,
    })


if __name__ == "__main__":
    main()
