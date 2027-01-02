#!/usr/bin/env python3
"""What the agents of past sessions cost at API prices, and where it went.

Every installed harness's sessions in the scope are read through its adapter's
spend(path), with their helper agents' logs and the runs nobody typed in. Each
model request is priced by prices.py. A request two logs hold, as a copied chat
does, counts once.

    spend.py --root R... | --all-projects  [--since D] [--until D]

The days are local ones, both kept: by default today and the 29 before it.
Prints one JSON object. A "usd" is null where nothing could be counted or priced:

- "since", "until", and "total_usd".
- "harnesses": "harness", "label", and "usd", each with a log in the span.
- "models": "harness", "model", "usd", and "requests".
- "places": "name", `T3 Code` or `outside T3 Code`, and "usd".
- "projects", "skills", and "helpers": "name" and "usd", the biggest first. A
  worktree counts for its main checkout, and a helper agent for the skill that
  started it; "helpers" holds only what helper agents spent.
- "causes": what made the chats costly, as causes.py's docstring says.
- "not_measured": "what" and "why": a model with no price, a log that could
  not be read, a harness that failed or has no reader, and what a harness's logs
  do not say.
"""

from __future__ import annotations

import argparse
import datetime as dt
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
from chats import Chats  # noqa: E402  # as above
from prices import Paid, Prices  # noqa: E402  # as above
from scores import Unread, read_scores  # noqa: E402  # as above

find_all = lib.load("find_all", os.path.join(SESSIONS, "find_all.py"))

WINDOW_DAYS = 30


def spend_of(harness: lib.Harness, path: str) -> lib.Spend:
    return harness.spend(path)


def paid(logs: list[read_logs.Log], span: lib.Scope, prices: Prices) -> Iterator[Paid]:
    """Each request of the span, once. A copied chat goes on after the one it
    copies, so the log that ended first keeps the requests both hold."""
    seen = set()
    for log in sorted((log for log in logs if log.value.requests), key=lambda log: log.value.requests[-1].at):
        for index, request in enumerate(log.value.requests):
            if request.id not in seen and span.in_window(request.at):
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


def not_measured(found: dict, logs: list[read_logs.Log], rows: list[Paid]) -> list[dict[str, str]]:
    label = {h["harness"]: h["label"] for h in found["harnesses"]}
    no_price = Counter(row.request.model for row in rows if row.usd is None)
    notes = Counter((label[log.harness], note) for log in logs if not log.why for note in log.value.notes)
    return [
        *({"what": h["label"], "why": h["error"]} for h in found["harnesses"] if h.get("error")),
        *({"what": u["harness"], "why": u["line"]} for u in found["unread"]),
        *({"what": model, "why": f"no price for {count(n, 'request')}"} for model, n in no_price.most_common()),
        *({"what": name, "why": f"{note} in {count(n, 'log')}"} for (name, note), n in notes.most_common()),
        *({"what": bad["path"], "why": bad["why"]} for bad in read_logs.unreadable(logs)),
    ]


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    lib.scope_args(ap)
    args = ap.parse_args()
    until = args.until or dt.date.today()
    since = args.since or until - dt.timedelta(days=WINDOW_DAYS - 1)
    prices = Prices.fetch()
    # A find goes by last activity, so it gets no last day: a session resumed later holds requests of the span.
    found = find_all.collect(lib.Scope(args.root, since, headless=True), "", [])
    span = lib.Scope(None, since, until)
    # A log with requests but none in the span has nothing to say about it.
    every = read_logs.read_all(found["sessions"], spend_of)
    logs = [log for log in every if log.why or not log.value.requests or any(span.in_window(r.at) for r in log.value.requests)]
    rows = list(paid([log for log in logs if not log.why], span, prices))

    installed = {h["harness"] for h in found["harnesses"] if h["installed"]}
    chats = Chats(found["sessions"], every, [h for h in find_all.adapters() if h.name in installed])

    unmeasured = not_measured(found, logs, rows)
    try:
        scores = read_scores()
    except Unread as e:
        scores = []
        unmeasured.append({"what": "cheaper models", "why": str(e)})

    silent = {log.harness: None for log in logs if log.why or log.value.notes}
    harnesses = {**silent, **add_up((row.log.harness, row.usd) for row in rows)}
    requests = Counter((row.log.harness, row.request.model) for row in rows)
    lib.print_json({
        "since": since.isoformat(),
        "until": until.isoformat(),
        "total_usd": dollars(add_up(("", usd) for usd in harnesses.values()).get("")),
        "harnesses": [{"harness": h["harness"], "label": h["label"], "usd": dollars(harnesses[h["harness"]])}
                      for h in found["harnesses"] if h["harness"] in harnesses],
        "models": [{"harness": harness, "model": model, "usd": usd, "requests": requests[harness, model]}
                   for (harness, model), usd in biggest(add_up(((row.log.harness, row.request.model), row.usd) for row in rows))],
        "places": named(("T3 Code" if row.log.value.in_t3 else "outside T3 Code", row.usd) for row in rows),
        "projects": named((chats.project(row.log), row.usd) for row in rows),
        "skills": named((chats.skill(row.log, row.index), row.usd) for row in rows),
        "helpers": named((name, row.usd) for row in rows if (name := chats.helper(row.log))),
        "causes": causes.report(rows, chats, prices, scores),
        "not_measured": unmeasured,
    })


if __name__ == "__main__":
    main()
