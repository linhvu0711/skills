#!/usr/bin/env python3
"""check_models.py: print the models that rival our best pick in each tier.

    check_models.py

It takes the picks from core/subagents/agents.sh and the FrontierCode 2.0
scores from Priors, and writes no file. Stdout is Markdown: one table row per
tier, one `no score: <model> <effort>` line per pick the scores do not hold,
and the credit line. Any failure is one `stop: <why>` line on stderr, exit 1,
with nothing on stdout.
"""

import argparse
import os
import sys
from decimal import Decimal

SUBAGENTS = os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "..", "..", "..", "core", "subagents")
sys.path.insert(0, SUBAGENTS)
from scores import CREDIT, Unread, key, read_scores, run  # noqa: E402  # core/subagents goes on sys.path above

# A rival scores within NEAR_POINTS of the best pick and costs at least CHEAPER
# less, or scores at least NEAR_POINTS more and costs the same or less. Decimal,
# as floats would drop a rival that sits exactly on a limit.
NEAR_POINTS = 3
CHEAPER = Decimal("0.25")

HARNESSES = ("claude", "codex", "antigravity")
AGENTS = os.path.join(SUBAGENTS, "agents.sh")


def read_picks():
    """{tier: [(model, effort), ...]}, each pick once, in table order."""
    tiers = {}
    for harness in HARNESSES:
        for line in run("read the tier table", "bash", AGENTS, "orders", harness).splitlines():
            tier, _checker, _company, model, effort = line.split()
            picks = tiers.setdefault(tier, [])
            if (model, effort) not in picks:
                picks.append((model, effort))
    return tiers


def rule_met(row, best):
    """Which rule makes row a rival of best, or None."""
    if row["cost"] is None:
        return None
    gain = row["score"] - best["score"]
    if gain >= NEAR_POINTS and row["cost"] <= best["cost"]:
        return f"at least {NEAR_POINTS} points more, costs no more"
    if abs(gain) <= NEAR_POINTS and row["cost"] <= best["cost"] * (1 - CHEAPER):
        return f"within {NEAR_POINTS} points, costs at least {CHEAPER:.0%} less"
    return None


def show(row):
    cost = "no cost" if row["cost"] is None else f"${row['cost']:.2f}"
    return f"{row['name']} {row['effort']}".rstrip() + f": {row['score']:.1f}, {cost}"


def rivals_cell(picks, best, scores):
    if best["cost"] is None:
        return "not judged: no cost for the best pick"
    rivals = {}
    for row in sorted(scores, key=lambda r: r["score"], reverse=True):
        rule = rule_met(row, best)
        if rule and (row["model"], row["effort"]) not in picks and row["model"] not in rivals:
            rivals[row["model"]] = f"{show(row)} ({rule})"
    return "; ".join(rivals.values()) or "None"


def main():
    argparse.ArgumentParser(description="Print the models that rival our best pick in each tier.").parse_args()
    try:
        tiers = read_picks()
        scores = read_scores()
    except Unread as e:
        sys.exit(f"stop: {e}")
    by_pick = {(r["model"], r["effort"]): r for r in scores}
    lines = ["| Tier | Best pick | Rivals |", "|---|---|---|"]
    missing = []
    for tier, picks in sorted(tiers.items()):
        keyed = [(key(model), effort) for model, effort in picks]
        missing += [f"no score: {model} {effort}" for model, effort in picks if (key(model), effort) not in by_pick]
        scored = [by_pick[k] for k in keyed if k in by_pick]
        if scored:
            best = max(scored, key=lambda r: r["score"])
            lines.append(f"| {tier} | {show(best)} | {rivals_cell(keyed, best, scores)} |")
        else:
            lines.append(f"| {tier} | no score for any pick | not judged |")
    print("\n".join(lines))
    if missing:
        print("\n" + "\n".join(f"- {line}" for line in dict.fromkeys(missing)))
    print("\n" + CREDIT)


if __name__ == "__main__":
    main()
