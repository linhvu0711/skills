#!/usr/bin/env python3
"""Build the agent cost page from its report file.

    build_report.py <report .json>

references/report.md of this skill lists the keys. Adds up the machines, leaves
out each find under 1% of that total, and writes the page next to the file.
Prints one line per find on the page, `1 <title> · $30 · 16%`, one
`left out: <title> · 0.8%` per other find, `total: $190`, and `page: <html
path>`, and exits 0. Prints each problem on stderr and exits 1, and keeps the
old page, when the file is bad.
"""

from __future__ import annotations

import argparse
import importlib.util
import json
import os
import sys
from collections.abc import Iterator

HERE = os.path.dirname(os.path.realpath(__file__))
# page.py sits in the core, off sys.path, so it is loaded by path.
_spec = importlib.util.spec_from_file_location("page", os.path.join(HERE, "..", "..", "..", "core", "page", "page.py"))
page = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(page)

KINDS = {"model": "Model too strong for the job", "long": "Long chat", "resumed": "Chat resumed after the cache was gone",
         "start": "Starting load", "output": "Large output"}
TOTALS = ("total_usd", "harnesses", "models", "places", "not_measured")
SPEND = (*TOTALS, "since", "until", "projects", "skills", "helpers", "limits")
SMALL = 1  # percent of the total; a find under it is left out
TABLE_ROWS = 8
HERE_NAME = "this machine"
NOT_MEASURED = "not measured"


def number(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def problems(report: dict) -> Iterator[str]:
    for key in ("spend", "scope"):
        if not isinstance(report.get(key), str) or not report[key]:
            yield f'"{key}" is not a text'
    missing = [key for key in ("machines", "notes", "finds") if not isinstance(report.get(key), list)]
    yield from (f'"{key}" is not a list' for key in missing)
    for n, machine in enumerate([] if "machines" in missing else report["machines"], 1):
        if not machine.get("name") or bool(machine.get("totals")) == bool(machine.get("why")):
            yield f'machine {n}: it needs a "name", and "totals" or "why"'
    for n, find in enumerate([] if "finds" in missing else report["finds"], 1):
        yield from (f"find {n}: {fault}" for fault in find_problems(find))


def find_problems(find: dict) -> Iterator[str]:
    for key in ("title", "why", "fix", "home"):
        if not find.get(key):
            yield f'no "{key}"'
    if find.get("kind") not in KINDS:
        yield f'kind "{find.get("kind")}" is not one of {", ".join(KINDS)}'
    if not number(find.get("saving_usd")) or find["saving_usd"] <= 0:
        yield '"saving_usd" is not a number above 0'
    if (find.get("kind") == "model") != bool(find.get("trial")):
        yield 'a find of the kind model has a "trial", and no other find has one'
    if (find.get("home") == "machine") != bool(find.get("command")):
        yield 'a find whose home is machine has a "command", and no other find has one'


def read_json(path: str, keys: tuple[str, ...]) -> dict:
    """The JSON object in a file, or a stop that names what is wrong with it."""
    try:
        with open(path, encoding="utf-8") as f:
            value = json.load(f)
    except (OSError, ValueError) as e:
        sys.exit(f"stop: cannot read {path}: {e}")
    if not isinstance(value, dict):
        sys.exit(f"stop: {path} is not a JSON object")
    missing = [key for key in keys if key not in value]
    if missing:
        sys.exit(f"stop: {path} has no {', '.join(missing)}")
    return value


def add_up(values) -> float | None:
    """The sum of what was measured, or None when nothing was."""
    known = [v for v in values if v is not None]
    return sum(known) if known else None


def money(usd: float | None) -> str:
    if usd is None:
        return NOT_MEASURED
    if 0 < usd < 0.01:
        return "under $0.01"
    return f"${usd:,.0f}" if usd >= 10 or usd == int(usd) else f"${usd:.2f}"


def percent(part: float) -> str:
    return f"{part:.0f}%" if part >= SMALL else f"{part:.1f}%"


def table(name: str, columns: dict[str, str], rows: list[dict], label: str) -> dict:
    """One table of the page: rows of the same label added up, the biggest
    first. columns gives each column's head by the key it shows."""
    groups = {}
    for row in rows:
        groups.setdefault(row[label], []).append(row)
    sums = [(group, [add_up(row.get(key) for row in mine) for key in columns]) for group, mine in groups.items()]
    sums.sort(key=lambda s: -max((usd or 0 for usd in s[1]), default=0))
    return {"name": name, "columns": list(columns.values()),
            "rows": [[group, *map(money, usds)] for group, usds in sums[:TABLE_ROWS]], "more": len(sums[TABLE_ROWS:])}


def tables(spend: dict, machines: list[dict], by_machine: list[dict]) -> list[dict]:
    measured = [spend, *(m["totals"] for m in machines if m.get("totals"))]
    cost = {"usd": "Cost"}

    def everywhere(key: str) -> list[dict]:
        return [row for totals in measured for row in totals[key]]

    # A linked machine sends no project, skill, or helper.
    local = f", {HERE_NAME}" if len(measured) > 1 else ""
    made = [
        table("Harness", {"usd": "Our count", "t3_usd": "T3's count"}, everywhere("harnesses"), "label"),
        table("Model", cost, everywhere("models"), "model"),
        table("Place", cost, everywhere("places"), "name"),
        table("Machine", cost, by_machine, "name"),
        *(table(name + local, cost, spend[key], "name") for name, key in (("Project", "projects"), ("Skill", "skills"), ("Helper", "helpers"))),
    ]
    return [t for t in made if t["rows"]]


def page_data(report: dict, spend: dict) -> tuple[dict, list[dict]]:
    """The page's data, and the finds too small for it. Every share on the page
    is of the one total here, all machines added."""
    machines = report["machines"]
    by_machine = [{"name": HERE_NAME, "usd": spend["total_usd"]},
                  *({"name": m["name"], "usd": m["totals"]["total_usd"] if m.get("totals") else None} for m in machines)]
    total = add_up(m["usd"] for m in by_machine)
    finds = sorted(({**f, "part": 100 * f["saving_usd"] / total if total else 0} for f in report["finds"]), key=lambda f: -f["saving_usd"])
    kept = [f for f in finds if f["part"] >= SMALL]
    missing = [*spend["not_measured"], *({"what": m["name"], "why": m["why"]} for m in machines if m.get("why")),
               *({**r, "what": f"{m['name']}, {r['what']}"} for m in machines if m.get("totals") for r in m["totals"]["not_measured"])]
    return {
        "scope": report["scope"], "since": spend["since"], "until": spend["until"],
        "total_usd": total, "total": money(total), "biggest": money(kept[0]["saving_usd"]) if kept else "None",
        "finds": [{**f, "kind": KINDS[f["kind"]], "saving": money(f["saving_usd"]), "percent": percent(f["part"]),
                   "share": round(100 * f["saving_usd"] / kept[0]["saving_usd"])} for f in kept],
        "nothing": "" if kept else "Nothing could be measured" if total is None else "Nothing costly",
        "tables": tables(spend, machines, by_machine),
        "notes": report["notes"],
        "limits": [f"{w['label']}, {w['window']}: {w['used_percent']:.0f}% used" for w in spend["limits"]],
        "not_measured": [f"{r['what']}: {r['why']}" for r in missing],
    }, [f for f in finds if f["part"] < SMALL]


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("report", help="the report .json")
    path = ap.parse_args().report
    report = read_json(path, ())
    found = list(problems(report))
    if found:
        sys.exit("\n".join(found))
    folder = os.path.dirname(os.path.abspath(path))
    spend = read_json(os.path.join(folder, report["spend"]), SPEND)
    for machine in report["machines"]:
        if machine.get("totals"):
            machine["totals"] = read_json(os.path.join(folder, machine["totals"]), TOTALS)
    data, small = page_data(report, spend)
    with open(os.path.join(HERE, "..", "assets", "report.html"), encoding="utf-8") as f:
        shell = f.read()
    for n, find in enumerate(data["finds"], 1):
        print(f"{n} {find['title']} · {find['saving']} · {find['percent']}")
    for find in small:
        print(f"left out: {find['title']} · {percent(find['part'])}")
    print(f"total: {data['total']}")
    page.write(os.path.splitext(path)[0] + ".html", page.fill(shell, data))


if __name__ == "__main__":
    main()
