#!/usr/bin/env python3
"""Sort measured problems by the report's lines and build the page.

    build_report.py <report .json>

references/report.md of this skill lists the keys. Writes the page next to the
file and exits 0. It prints `page: <html path>`, then one line per problem, the
biggest saving first, as `P2 ticket <title>`. P2 is the second problem of the
file, whatever the order. The verdict is `ticket`, `known` for a problem an
open issue covers, or `small` for one that passes none of the lines. The last
line, `new in round <n>: P5 P6` or `new in round <n>: none`, names the tickets
the last round found.

Prints each problem of the file on stderr and exits 1, and keeps the old page,
when the file is bad.
"""
import argparse
import importlib.util
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
# page.py sits in the core, off sys.path, so it is loaded by path.
_spec = importlib.util.spec_from_file_location("page", os.path.join(HERE, "..", "..", "..", "core", "page", "page.py"))
page = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(page)

MAX_ROUNDS = 3
STOPPED = {"", "dry", "cap"}
MARKS = {"wait", "money", "both"}
RISKS = {"low", "medium", "high"}
REPORT_TEXTS = ("repo", "commit", "date", "kind", "currency")
PROBLEM_TEXTS = ("title", "area", "cause", "fix", "target", "method")
LINES = {"wait": ("ms", "uses_month"), "money": ("month",), "limit": ("percent", "drop")}


def number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and value >= 0


def texts(item, keys):
    yield from (f'"{key}" is not a text' for key in keys if not isinstance(item.get(key), str) or not item[key])


def may_be_empty(item, keys):
    yield from (f'"{key}" is not a text, empty when there is none' for key in keys if not isinstance(item.get(key), str))


def numbers(item, keys):
    yield from (f'"{key}" is not a number of 0 or more' for key in keys if not number(item.get(key)))


def problems(report):
    yield from texts(report, REPORT_TEXTS)
    yield from may_be_empty(report, ("local",))
    if report.get("rounds") not in range(1, MAX_ROUNDS + 1):
        yield f'"rounds" is not 1 to {MAX_ROUNDS}'
    if report.get("stopped") not in STOPPED:
        yield '"stopped" is not dry, cap, or empty'
    for name, keys in LINES.items():
        line = (report.get("lines") or {}).get(name) or {}
        yield from (f'line "{name}": {fault}' for fault in texts(line, ("why",)))
        yield from (f'line "{name}": "{key}" is not a number above 0' for key in keys if not number(line.get(key)) or not line[key])
    for name, keys in (("providers", ("name", "read")), ("not_measured", ("what", "needs"))):
        if not isinstance(report.get(name), list):
            yield f'"{name}" is not a list'
            continue
        for n, item in enumerate(report[name], 1):
            yield from (f"{name} {n}: {fault}" for fault in texts(item, keys))
    if not isinstance(report.get("problems"), list):
        yield '"problems" is not a list'
        return
    for n, problem in enumerate(report["problems"], 1):
        yield from (f"P{n}: {fault}" for fault in problem_faults(problem, report.get("rounds")))


def problem_faults(problem, rounds):
    yield from texts(problem, PROBLEM_TEXTS)
    yield from may_be_empty(problem, ("ask", "known"))
    if not number(problem.get("round")) or not number(rounds) or not 1 <= problem["round"] <= rounds:
        yield '"round" is not one of the rounds that ran'
    if problem.get("mark") not in MARKS:
        yield f'mark "{problem.get("mark")}" is not wait, money, or both'
    if problem.get("risk") not in RISKS:
        yield f'risk "{problem.get("risk")}" is not low, medium, or high'
    if not isinstance(problem.get("places"), list) or not problem["places"]:
        yield '"places" is not a list with a place in it'
    if not any(problem.get(name) for name in LINES):
        yield 'no "wait", "money", or "limit": a suspect with no number goes in "not_measured"'
    for timing in problem.get("wait") or []:
        yield from (f"wait: {fault}" for fault in texts(timing, ("case",)))
        yield from (f"wait: {fault}" for fault in numbers(timing, ("uses_month",)))
        for side in ("before", "off"):
            yield from (f'wait "{side}": {fault}' for fault in numbers(timing.get(side) or {}, ("median", "low", "high")))
    if problem.get("money"):
        yield from (f"money: {fault}" for fault in texts(problem["money"], ("sum",)))
        yield from (f"money: {fault}" for fault in numbers(problem["money"], ("before", "after")))
    if problem.get("limit"):
        yield from (f"limit: {fault}" for fault in texts(problem["limit"], ("name",)))
        yield from (f"limit: {fault}" for fault in numbers(problem["limit"], ("before", "after")))


# Each function below says how many times a problem passes one line, or 0 when
# it does not pass. A problem just at a line gives 1, so the three add up.

def times_wait(timing, line):
    before, off = timing["before"], timing["off"]
    saved = before["median"] - off["median"]
    spread = max(before["high"] - before["low"], off["high"] - off["low"])
    if saved <= spread or saved < line["ms"] or timing["uses_month"] < line["uses_month"]:
        return 0
    # The line has two numbers. The root keeps waits in order of their full
    # effect, and on the same scale as money, which has one.
    return math.sqrt(saved / line["ms"] * timing["uses_month"] / line["uses_month"])


def times_money(money, line):
    saved = money["before"] - money["after"]
    return saved / line["month"] if saved >= line["month"] else 0


def times_limit(limit, line):
    drop = limit["before"] - limit["after"]
    return drop / line["drop"] if limit["before"] >= line["percent"] and drop >= line["drop"] else 0


def size(problem, lines):
    total = max((times_wait(timing, lines["wait"]) for timing in problem.get("wait") or []), default=0)
    if problem.get("money"):
        total += times_money(problem["money"], lines["money"])
    if problem.get("limit"):
        total += times_limit(problem["limit"], lines["limit"])
    return total


def sorted_problems(report):
    rated = [(size(problem, report["lines"]), {**problem, "id": f"P{n}"}) for n, problem in enumerate(report["problems"], 1)]
    rated.sort(key=lambda pair: -pair[0])
    return [{**problem, "verdict": "small" if not times else "known" if problem["known"] else "ticket"} for times, problem in rated]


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
    ordered = sorted_problems(report)
    page.write(os.path.splitext(path)[0] + ".html", page.fill(shell, {**report, "problems": ordered}))
    for problem in ordered:
        print(problem["id"], problem["verdict"], problem["title"])
    new = [p["id"] for p in ordered if p["verdict"] == "ticket" and p["round"] == report["rounds"]]
    print(f"new in round {report['rounds']}: {' '.join(new) or 'none'}")


if __name__ == "__main__":
    main()
