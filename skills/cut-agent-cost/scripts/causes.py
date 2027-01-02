"""What made the chats of a span of days costly, in five kinds.

A request pays again for all its chat holds, so each kind but the last is some
of the tokens in a request and what those paid. Kinds can count the same
tokens twice, so their dollars are never added up.

- "long": the tokens past 200,000 that were already in the chat, in each request.
- "resumed": a chat left for 5 minutes or more, whose cache was gone at the
  next request: what the tokens paid over the cache price.
- "start": the tokens a chat held at its first request, in each request.
- "output": each tool output over 20,000 characters, in each request that
  carries it.
- "model": what each job cost by model and effort. A job is a helper, or else
  a skill.

``report`` gives one object per kind: "usd", "count", and "groups", the 10
biggest, each with its own "usd", "count", and "examples", the paths of its 5
biggest logs. "count" counts chats, and for "resumed" the times it happened and
for "output" the outputs. A group also has:

- "long" and "resumed": "skill" and "project".
- "start": "harness", "helper", empty for a chat of its own, "median_tokens", and
  "usd_per_10k", what 10,000 fewer tokens at the start would have saved.
- "output": "source", the tool, or the program when the tool was the shell.
- "model": "job", "model", "effort", its "score", and "cheaper": each model of
  the same family that costs less per task, as "model", "effort", "score", and
  "saving_usd". "why" says why there can be none.
"""

from __future__ import annotations

import os
import statistics
import sys
from collections import defaultdict
from collections.abc import Callable, Iterator
from typing import NamedTuple

HERE = os.path.dirname(os.path.realpath(__file__))
CORE = os.path.join(HERE, "..", "..", "..", "core")
sys.path[:0] = [HERE, os.path.join(CORE, "sessions"), os.path.join(CORE, "subagents")]
import adapter_lib as lib  # noqa: E402  # adapter_lib imports only after the sys.path line above
from chats import Chats  # noqa: E402  # as above
from prices import Paid, Prices  # noqa: E402  # as above
from programs import program  # noqa: E402  # as above
from scores import key  # noqa: E402  # as above

LONG_CHAT = 200_000  # tokens
AWAY = 5 * 60  # seconds; the short cache lives this long
CACHE_GONE = 0.5  # of what the chat held, not read from the cache
FRESH_START = 0.6  # of what the last request held; under it the chat was cut down
LARGE_OUTPUT = 20_000  # characters
CHARS_PER_TOKEN = 4
TOP_GROUPS, EXAMPLES = 10, 5


class Hit(NamedTuple):
    """The dollars of one cause in one request, and the output they are for, if any."""

    index: int
    usd: float
    output: int = -1


class Part(NamedTuple):
    """Some dollars of a group: the thing it counts, and the log it is in."""

    group: tuple
    usd: float
    thing: tuple
    path: str


def fresh_start(requests: list[lib.Request], i: int) -> bool:
    return requests[i].held < FRESH_START * requests[i - 1].held


def carried(requests: list[lib.Request], i: int) -> int:
    """The tokens of a request that the one before it held too."""
    return min(requests[i].held, requests[i - 1].held) if i else 0


def long(spend: lib.Spend, prices: Prices) -> Iterator[Hit]:
    for i, r in enumerate(spend.requests):
        if carried(spend.requests, i) > LONG_CHAT:
            yield Hit(i, prices.span(r, LONG_CHAT, carried(spend.requests, i)))


def resumed(spend: lib.Spend, prices: Prices) -> Iterator[Hit]:
    for i, r in enumerate(spend.requests[1:], 1):
        before = spend.requests[i - 1]
        lost = carried(spend.requests, i) - r.read
        rates = prices.rates(r)
        if (rates and r.at - before.at >= AWAY and r.model == before.model and not fresh_start(spend.requests, i)
                and lost > CACHE_GONE * carried(spend.requests, i)):
            yield Hit(i, lost * (prices.paid_rate(r, rates) - rates.read))


def start(spend: lib.Spend, prices: Prices) -> Iterator[Hit]:
    for i, r in enumerate(spend.requests):
        yield Hit(i, prices.span(r, 0, min(r.held, spend.requests[0].held)))


def output(spend: lib.Spend, prices: Prices) -> Iterator[Hit]:
    requests = spend.requests
    at, before = 0.0, -1
    for n, out in enumerate(spend.outputs):
        if not 0 < out.before < len(requests):
            continue
        if out.before != before:
            # It lies after what the last request held and what the model then wrote.
            before = out.before
            at = requests[before - 1].held + requests[before - 1].output
        tokens = out.chars / CHARS_PER_TOKEN
        if out.chars > LARGE_OUTPUT:
            for i in range(before, len(requests)):
                if fresh_start(requests, i):
                    break
                yield Hit(i, prices.span(requests[i], at, min(at + tokens, requests[i].held)), n)
        at += tokens


def kind(names: tuple[str, ...], parts: list[Part], more: Callable[[tuple, list[Part]], dict] = lambda group, mine: {}) -> dict:
    """The object of one kind. names are the keys of a part's group, and more
    gives a group's own numbers."""
    groups = defaultdict(list)
    for part in parts:
        if part.usd > 0:
            groups[part.group].append(part)
    biggest = sorted(groups.items(), key=lambda g: -sum(p.usd for p in g[1]))
    return {
        "usd": round(sum(p.usd for mine in groups.values() for p in mine), 4),
        "count": len({p.thing for mine in groups.values() for p in mine}),
        "groups": [{**dict(zip(names, group)), "usd": round(sum(p.usd for p in mine), 4), "count": len({p.thing for p in mine}),
                    **more(group, mine), "examples": biggest_logs(mine)} for group, mine in biggest[:TOP_GROUPS]],
    }


def biggest_logs(parts: list[Part]) -> list[str]:
    by_log = defaultdict(float)
    for part in parts:
        by_log[part.path] += part.usd
    return sorted(by_log, key=lambda path: -by_log[path])[:EXAMPLES]


def cheaper(model: str, effort: str, usd: float, scores: list[dict]) -> dict:
    """The models of the same family that cost less per task, and what each
    would have saved on usd."""
    own = next((s for s in scores if (s["model"], s["effort"]) == (key(model), effort)), None)
    if not own or not own["cost"]:
        return {"score": round(float(own["score"]), 1) if own else None, "cheaper": [],
                "why": "no scores" if not scores else f"{'no cost' if own else 'no score'} for {model} {effort}".rstrip()}
    family = key(model).split("-")[0]
    rows = [s for s in scores if s["model"].split("-")[0] == family and s["cost"] is not None and s["cost"] < own["cost"]]
    return {"score": round(float(own["score"]), 1), "cheaper": [
        {"model": s["model"], "effort": s["effort"], "score": round(float(s["score"]), 1), "saving_usd": round(usd * float(1 - s["cost"] / own["cost"]), 4)}
        for s in sorted(rows, key=lambda s: -s["score"])]}


def report(rows: list[Paid], chats: Chats, prices: Prices, scores: list[dict]) -> dict:
    """The five kinds over the requests of a span, as the module docstring says."""
    logs = {row.log.path: row.log for row in rows}
    counted = {(row.log.path, row.index) for row in rows}

    def parts(hits: Callable, group: Callable, thing: Callable) -> list[Part]:
        # Each log is read whole, so a chat begun before the span has its true start; only the span's requests count.
        return [Part(group(log, hit), hit.usd, thing(log, hit), log.path)
                for log in logs.values() for hit in hits(log.value, prices) if (log.path, hit.index) in counted]

    def skill_project(log, hit):
        return chats.skill(log, hit.index), chats.project(log)

    def source(log, hit):
        out = log.value.outputs[hit.output]
        return (program(out.command) if out.command else out.tool,)

    def start_numbers(group, mine):
        held = {path: logs[path].value.requests[0].held for path in {p.path for p in mine}}
        return {"median_tokens": round(statistics.median(held.values())),
                "usd_per_10k": round(sum(p.usd * min(1, 10_000 / held[p.path]) for p in mine), 4)}

    return {
        "long": kind(("skill", "project"), parts(long, skill_project, lambda log, hit: (log.path,))),
        "resumed": kind(("skill", "project"), parts(resumed, skill_project, lambda log, hit: (log.path, hit.index))),
        "start": kind(("harness", "helper"), parts(start, lambda log, hit: (log.harness, chats.helper(log)), lambda log, hit: (log.path,)),
                      start_numbers),
        "output": kind(("source",), parts(output, source, lambda log, hit: (log.path, hit.output))),
        "model": kind(("job", "model", "effort"), [
            Part((chats.helper(row.log) or chats.skill(row.log, row.index), row.request.model, row.request.effort), row.usd or 0,
                 (row.log.path,), row.log.path) for row in rows],
            lambda group, mine: cheaper(group[1], group[2], sum(p.usd for p in mine), scores)),
    }
