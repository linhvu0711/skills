#!/usr/bin/env python3
"""Build the agent speed page from its report file.

    build_report.py <report .json>

references/report.md of this skill lists the keys. Writes the page next to the
file, prints `page: <html path>`, and exits 0. Prints each problem on stderr
and exits 1, and keeps the old page, when the file is bad.
"""

import argparse
import importlib.util
import json
import os
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
# page.py sits in the core, off sys.path, so it is loaded by path.
_spec = importlib.util.spec_from_file_location("page", os.path.join(HERE, "..", "..", "..", "core", "page", "page.py"))
page = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(page)

TEXTS = ("repo", "since", "until", "main_why")
LISTS = ("machine", "notes", "not_measured", "not_read", "finds")
MAIN = {"waiting": "Waiting", "compute": "Compute", "both": "Both"}
KINDS = {"slow": "Slow command", "wait": "Sleep or wait loop", "twice": "Work done twice",
         "clash": "Agents slow each other down", "full": "Full disk or memory"}
RISKS = {"low", "medium", "high"}
UNITS = {"h", "GB"}


def number(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def problems(report: dict):
    for key in TEXTS:
        if not isinstance(report.get(key), str) or not report[key]:
            yield f'"{key}" is not a text'
    for key in ("sessions", "waited_h"):
        if not number(report.get(key)):
            yield f'"{key}" is not a number'
    if report.get("main") not in MAIN:
        yield f'"main" is "{report.get("main")}", not waiting, compute, or both'
    missing = [key for key in LISTS if not isinstance(report.get(key), list)]
    yield from (f'"{key}" is not a list' for key in missing)
    for key in ("not_measured", "not_read"):
        if key not in missing and not all(isinstance(r, dict) and r.get("what") and r.get("why") for r in report[key]):
            yield f'"{key}" has an entry with no "what" or no "why"'
    for n, find in enumerate([] if "finds" in missing else report["finds"], 1):
        yield from (f"find {n}: {fault}" for fault in find_problems(find))


def find_problems(find: dict):
    for key in ("title", "why", "fix", "home"):
        if not find.get(key):
            yield f'no "{key}"'
    if find.get("kind") not in KINDS:
        yield f'kind "{find.get("kind")}" is not one of {", ".join(KINDS)}'
    if find.get("risk") not in RISKS:
        yield f'risk "{find.get("risk")}" is not low, medium, or high'
    win = find.get("win") or {}
    if not number(win.get("value")) or win["value"] <= 0 or win.get("unit") not in UNITS:
        yield 'win is not a "value" above 0 with the "unit" h or GB'
    if (find.get("home") == "machine") != bool(find.get("command")):
        yield 'a find whose home is machine has a "command", and no other find has one'


def page_data(report: dict) -> dict:
    first = "GB" if report["main"] == "compute" else "h"
    finds = sorted(report["finds"], key=lambda f: (f["win"]["unit"] != first, -f["win"]["value"]))
    most = {unit: max((f["win"]["value"] for f in finds if f["win"]["unit"] == unit), default=0) for unit in UNITS}
    return {**report, "main": MAIN[report["main"]],
            "finds": [{**f, "kind": KINDS[f["kind"]], "share": round(100 * f["win"]["value"] / most[f["win"]["unit"]])} for f in finds]}


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("report", help="the report .json")
    path = ap.parse_args().report
    try:
        with open(path, encoding="utf-8") as f:
            report = json.load(f)
    except (OSError, ValueError) as e:
        sys.exit(f"stop: cannot read {path}: {e}")
    found = list(problems(report))
    if found:
        sys.exit("\n".join(found))
    with open(os.path.join(HERE, "..", "assets", "report.html"), encoding="utf-8") as f:
        shell = f.read()
    page.write(os.path.splitext(path)[0] + ".html", page.fill(shell, page_data(report)))


if __name__ == "__main__":
    main()
