#!/usr/bin/env python3
"""Run commands again and measure each: time, CPU, and memory.

    measure.py --folder DIR <command>...

Each command runs five times in DIR, as `bash -c` runs it, one run at
a time. Two or more commands run in turns, so an old way and a new one meet
the same machine. A run that exits non-zero, or passes ten minutes, ends that
command: what it took is no timing.

Prints {"folder", "cores", "load_before", "commands"}, where "load_before" is
the one-minute load when it started. Each command holds "command", "seconds"
(one per good run), and either "failed", the reason it has no timing, or
"median_s", "spread_s" (lowest and highest), "cpu_s" (median CPU seconds of the
command and all it started), "cores_used" (CPU seconds over seconds), and
"peak_mb" (the most memory its processes held at once, in any run).
"""

import argparse
import json
import os
import signal
import statistics
import subprocess
import sys
import tempfile
import threading
import time

RUNS = 5
RUN_LIMIT_S = 600
SAMPLE_S = 0.25
RSS_UNIT = 1 if sys.platform == "darwin" else 1024  # ru_maxrss is in bytes on macOS, in KB elsewhere


def group_memory(group: int) -> int:
    """The bytes of memory every process of a process group holds now."""
    listed = subprocess.run(["ps", "-axo", "pgid=,rss="], capture_output=True, text=True).stdout
    rows = (line.split() for line in listed.splitlines())
    return sum(int(row[1]) for row in rows if len(row) == 2 and row[0] == str(group)) * 1024


def end_group(group: int) -> None:
    try:
        os.killpg(group, signal.SIGKILL)
    except ProcessLookupError:
        pass


def run_once(command: str, folder: str) -> dict:
    """One run: its seconds, CPU seconds, and peak bytes, or why it failed."""
    with tempfile.TemporaryFile() as output:
        start = time.monotonic()
        # Its own process group, so its memory adds up and the limit ends all of it.
        proc = subprocess.Popen(["bash", "-c", command], cwd=folder, stdin=subprocess.DEVNULL,
                                stdout=output, stderr=subprocess.STDOUT, start_new_session=True)
        done, late, peak = threading.Event(), threading.Event(), [0]

        def watch():
            while not done.wait(SAMPLE_S):
                peak[0] = max(peak[0], group_memory(proc.pid))
                if time.monotonic() - start > RUN_LIMIT_S:
                    late.set()
                    end_group(proc.pid)
                    return

        watcher = threading.Thread(target=watch)
        watcher.start()
        _, status, usage = os.wait4(proc.pid, 0)
        seconds = time.monotonic() - start
        proc.returncode = os.waitstatus_to_exitcode(status)
        done.set()
        watcher.join()
        # A server the command left running would slow the next run.
        end_group(proc.pid)
        if late.is_set():
            return {"failed": f"passed {RUN_LIMIT_S} s"}
        if proc.returncode != 0:
            output.seek(0)
            lines = output.read().decode("utf-8", "replace").strip().splitlines()
            return {"failed": f"exited {proc.returncode}: {lines[-1] if lines else 'no output'}"}
        return {"seconds": seconds, "cpu": usage.ru_utime + usage.ru_stime,
                "peak": max(peak[0], usage.ru_maxrss * RSS_UNIT)}


def measured(command: str, runs: list[dict]) -> dict:
    good = [r for r in runs if "failed" not in r]
    out = {"command": command, "seconds": [round(r["seconds"], 2) for r in good]}
    if len(good) < len(runs):
        return {**out, "failed": f"run {len(runs)} {runs[-1]['failed']}"}
    median = statistics.median(r["seconds"] for r in good)
    cpu = statistics.median(r["cpu"] for r in good)
    return {**out, "median_s": round(median, 2), "spread_s": [min(out["seconds"]), max(out["seconds"])],
            "cpu_s": round(cpu, 2), "cores_used": round(cpu / median, 1),
            "peak_mb": round(max(r["peak"] for r in good) / 1e6)}


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--folder", required=True, help="where the commands run, a copy of the repo")
    ap.add_argument("command", nargs="+", help="one shell command, in quotes")
    args = ap.parse_args()
    if not os.path.isdir(args.folder):
        sys.exit(f"stop: no folder {args.folder}")
    load = round(os.getloadavg()[0], 2)
    runs = {command: [] for command in args.command}
    for _ in range(RUNS):
        for command, taken in runs.items():
            if not (taken and "failed" in taken[-1]):
                taken.append(run_once(command, args.folder))
    print(json.dumps({"folder": args.folder, "cores": os.cpu_count(), "load_before": load,
                      "commands": [measured(c, r) for c, r in runs.items()]}, indent=2))


if __name__ == "__main__":
    main()
