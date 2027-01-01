#!/usr/bin/env python3
"""What this machine has, and how often it was near its limit.

    machine.py <folder>...

Prints {"cores", "memory_gb", "disks", "history"}. "disks" has one entry for
each folder named, the home folder, and the temp folder: "path", "size_gb",
"free_gb", and "in_memory", true when the folder's files take memory, as a
tmpfs does. "history" comes from the files sysstat keeps: "from", "to",
"samples", "minutes" between two samples, "cpu_near" and "memory_near" (how
many samples were 90% busy or more, or had 10% of the memory or less left),
and "cpu_worst" and "memory_worst", each with its "percent" in use and "at".
A machine that keeps none gives {"none": "<why>"}. A sample is an average, so
a peak of a minute or two does not show in it.
"""

import argparse
import glob
import json
import os
import shutil
import statistics
import subprocess
import tempfile
from datetime import datetime

HISTORY = ("/var/log/sysstat/sa[0-9]*", "/var/log/sa/sa[0-9]*")  # Debian's folder, then Red Hat's
NEAR = 90  # percent in use


def in_memory(folder: str) -> bool:
    """Whether the folder sits on a tmpfs. Only Linux lists its mounts in a file."""
    try:
        with open("/proc/mounts", encoding="utf-8") as f:
            mounts = [line.split()[1:3] for line in f]
    except OSError:
        return False
    real = os.path.realpath(folder)
    over = [(len(at), kind) for at, kind in mounts if real == at or real.startswith(at.rstrip("/") + "/")]
    return max(over, default=(0, ""))[1] == "tmpfs"


def disk(folder: str) -> dict:
    use = shutil.disk_usage(folder)
    return {"path": folder, "size_gb": round(use.total / 1e9, 1), "free_gb": round(use.free / 1e9, 1),
            "in_memory": in_memory(folder)}


def samples(file: str) -> list[dict]:
    """The samples of one day's file, each with its time, and the percent of
    the CPU and of the memory in use."""
    done = subprocess.run(["sadf", "-j", file, "--", "-u", "-r"], capture_output=True, text=True)
    if done.returncode != 0:
        return []
    out = []
    for host in json.loads(done.stdout)["sysstat"]["hosts"]:
        for s in host.get("statistics", []):
            if "cpu-load" not in s or "memory" not in s:
                continue
            at, memory = s["timestamp"], s["memory"]
            # sysstat gives no total, so it comes from memused and its percent. avail
            # also counts the cache, which a program that asks for memory gets.
            total = memory["memused"] / memory["memused-percent"] * 100 if memory["memused-percent"] else 0
            out.append({"at": f'{at["date"]} {at["time"]}', "cpu": 100 - s["cpu-load"][0]["idle"],
                        "memory": 100 - memory["avail"] / total * 100 if total else 0})
    return out


def history() -> dict:
    files = [f for pattern in HISTORY for f in glob.glob(pattern)]
    if not files:
        return {"none": "this machine keeps no CPU and memory history (sysstat is not set up)"}
    if not shutil.which("sadf"):
        return {"none": "sadf, which reads the history in " + os.path.dirname(files[0]) + ", is not installed"}
    found = sorted((s for f in files for s in samples(f)), key=lambda s: s["at"])
    if not found:
        return {"none": "sadf could read none of the files in " + os.path.dirname(files[0])}
    times = [datetime.fromisoformat(s["at"]) for s in found]
    gaps = [(b - a).total_seconds() / 60 for a, b in zip(times, times[1:])]
    out = {"from": found[0]["at"], "to": found[-1]["at"], "samples": len(found),
           "minutes": round(statistics.median(gaps)) if gaps else None}
    for what in ("cpu", "memory"):
        worst = max(found, key=lambda s: s[what])
        out[f"{what}_near"] = sum(s[what] >= NEAR for s in found)
        out[f"{what}_worst"] = {"percent": round(worst[what]), "at": worst["at"]}
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("folder", nargs="+", help="a folder whose disk counts, such as the repo")
    folders = dict.fromkeys(os.path.abspath(f) for f in [*ap.parse_args().folder, os.path.expanduser("~"), tempfile.gettempdir()])
    memory = os.sysconf("SC_PAGE_SIZE") * os.sysconf("SC_PHYS_PAGES")
    print(json.dumps({"cores": os.cpu_count(), "memory_gb": round(memory / 1e9, 1),
                      "disks": [disk(f) for f in folders], "history": history()}, indent=2))


if __name__ == "__main__":
    main()
