"""The FrontierCode 2.0 scores of our model families, from Priors.

``read_scores()`` fetches them: how well a model does at an effort, and what a
task costs with it. A read that fails raises ``Unread`` with the reason.
"""

import json
import shutil
import subprocess
from decimal import Decimal

FAMILIES = ("claude", "gpt", "gemini", "grok", "muse")
SCORES_URL = "https://mypriors.com/api/v1/benchmarks/aa-frontiercode-2-0"
TIME_LIMIT = 30
CREDIT = (
    "Scores: [Priors](https://mypriors.com/benchmarks/aa-frontiercode-2-0), from "
    "[Artificial Analysis](https://artificialanalysis.ai/evaluations/frontiercode-2-0). "
    "A score is out of 100, and a cost is dollars per task."
)


class Unread(Exception):
    """A read that failed, and why."""


def key(model):
    # Priors writes claude-opus-5.6 and aa-muse-wonder; the tier table writes claude-opus-5-6.
    return model.removeprefix("aa-").replace(".", "-")


def run(what, *args):
    if not shutil.which(args[0]):
        raise Unread(f"could not {what}: {args[0]} is not installed; install it and run again")
    done = subprocess.run(args, capture_output=True, text=True)
    if done.returncode != 0:
        lines = done.stderr.strip().splitlines()
        raise Unread(f"could not {what}: {lines[-1] if lines else f'exit {done.returncode}'}")
    return done.stdout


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
        raise Unread(f"could not read the answer of Priors: expected scores with a name, a model, and a score at {SCORES_URL}")
    return [r for r in rows if r["model"].split("-")[0] in FAMILIES]
