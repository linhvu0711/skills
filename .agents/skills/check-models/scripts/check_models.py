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
import json
import os
import shutil
import subprocess
import sys
from decimal import Decimal

# A rival scores within NEAR_POINTS of the best pick and costs at least CHEAPER
# less, or scores at least NEAR_POINTS more and costs the same or less. Decimal,
# as floats would drop a rival that sits exactly on a limit.
NEAR_POINTS = 3
CHEAPER = Decimal("0.25")
FAMILIES = ("claude", "gpt", "gemini", "grok", "muse")

HARNESSES = ("claude", "codex", "antigravity")
SCORES_URL = "https://mypriors.com/api/v1/benchmarks/aa-frontiercode-2-0"
TIME_LIMIT = 30
CREDIT = (
    "Scores: [Priors](https://mypriors.com/benchmarks/aa-frontiercode-2-0), from "
    "[Artificial Analysis](https://artificialanalysis.ai/evaluations/frontiercode-2-0). "
    "A score is out of 100, and a cost is dollars per task."
)
AGENTS = os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "..", "..", "..", "core", "subagents", "agents.sh")


def key(model):
    # Priors writes claude-opus-5.6 and aa-muse-wonder; the tier table writes claude-opus-5-6.
    return model.removeprefix("aa-").replace(".", "-")


def run(what, *args):
    if not shutil.which(args[0]):
        sys.exit(f"stop: could not {what}: {args[0]} is not installed; install it and run again")
    done = subprocess.run(args, capture_output=True, text=True)
    if done.returncode != 0:
        lines = done.stderr.strip().splitlines()
        sys.exit(f"stop: could not {what}: {lines[-1] if lines else f'exit {done.returncode}'}")
    return done.stdout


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


def is_number(value):
    return isinstance(value, (int, Decimal)) and not isinstance(value, bool)


def read_scores():
    """The rows of our families: name, model, effort, score, and cost, with
    effort "" and cost None when Priors lists none."""
    try:
        text = run("reach Priors", "curl", "-fsS", "--max-time", str(TIME_LIMIT), SCORES_URL)
        rows = [
            {"name": r["name"], "model": key(r["model"]), "effort": r.get("effort") or "", "score": r["score"], "cost": r.get("costUsd")}
            for r in json.loads(text, parse_float=Decimal)["scores"]
        ]
        readable = bool(rows) and all(is_number(r["score"]) and (r["cost"] is None or is_number(r["cost"])) for r in rows)
    except (ValueError, KeyError, TypeError, AttributeError):
        readable = False
    if not readable:
        sys.exit(f"stop: could not read the answer of Priors: expected scores with a name, a model, and a score at {SCORES_URL}")
    return [r for r in rows if r["model"].split("-")[0] in FAMILIES]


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
    tiers = read_picks()
    scores = read_scores()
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
