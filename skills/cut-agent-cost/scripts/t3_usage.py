"""T3 Code's own count of what each harness cost, and how much of each plan is used.

It counts every chat on the machine and gives no project, skill, or helper, so
it checks our count and stands in for a harness we cannot read.
"""

from __future__ import annotations

import concurrent.futures
import datetime as dt
import json
import os
import signal
import subprocess
from collections import defaultdict
from typing import NamedTuple

T3_CLI = os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "..", "..", "core", "subagents", "t3-cli.sh")
TIME_LIMIT = 120  # seconds
# T3's limits name Claude Code another way than its costs and our adapters do.
HARNESS = {"claudeAgent": "claude"}


class Usage(NamedTuple):
    """The dollars by harness, its name for people, each window of each plan as
    "harness", "label", "window", and "used_percent", and why some of it is missing."""

    usd: dict[str, float]
    labels: dict[str, str]
    limits: list[dict]
    whys: list[str]


class Failed(Exception):
    pass


def _ask(t3: str, *args: str) -> dict:
    """The answer of one `t3 usage` command. An error names the command alone:
    what T3 prints can hold the account's email."""
    what = f"t3 usage {args[0]}"
    done = subprocess.Popen([t3, "usage", *args], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, start_new_session=True)
    try:
        out, _ = done.communicate(timeout=TIME_LIMIT)
    except subprocess.TimeoutExpired:
        # t3 is a shell script whose child holds stdout open, so its whole group goes.
        os.killpg(done.pid, signal.SIGKILL)
        raise Failed(f"{what} took over {TIME_LIMIT} s")
    if done.returncode:
        raise Failed(f"{what} failed: exit {done.returncode}")
    try:
        return json.loads(out)
    except ValueError:
        raise Failed(f"{what} gave no JSON")


def read(since: dt.date, until: dt.date) -> Usage:
    found = subprocess.run(["bash", T3_CLI], capture_output=True, text=True)
    if found.returncode:
        return Usage({}, {}, [], [found.stderr.strip().removeprefix("stop: ")])
    t3 = found.stdout.strip()
    with concurrent.futures.ThreadPoolExecutor() as pool:
        asked = [pool.submit(_ask, t3, "cost", "--since", since.isoformat(), "--until", until.isoformat()), pool.submit(_ask, t3, "limits")]
    whys = [str(e) for job in asked if (e := job.exception())]
    cost, plans = ({} if job.exception() else job.result() for job in asked)

    usd = defaultdict(float)
    for bucket in cost.get("buckets", []):
        usd[bucket["provider"]] += bucket["costUsd"] or 0
    accounts = [(HARNESS.get(a["driver"], a["driver"]), a) for a in plans.get("accounts", [])]
    return Usage(
        usd={harness: dollars for harness, dollars in usd.items() if dollars},
        labels={harness: a["displayName"] for harness, a in accounts},
        limits=[{"harness": harness, "label": a["displayName"], "window": w["label"], "used_percent": round(w["usedPercent"], 1)}
                for harness, a in accounts for w in (a.get("limits") or {}).get("windows") or []],
        whys=whys)
