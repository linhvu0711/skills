#!/usr/bin/env python3
"""How many sessions read each file of a repo, across every harness.

Every installed harness's sessions of every project in the window are read
through its adapter's uses(path): the files a read tool opened, and the files
a shell command read with cat. A path counts for a file of the repo when its
real path is that tracked file. A session counts once per file.

    read_count.py [--root R] [--since D] [--until D]

--root defaults to the git top folder of the current folder, and --since to
30 days before today. Prints {"since", "until", "harnesses", "unread",
"sessions", "unreadable", "files": [{"path", "reads"}], "skills": []}, with
"harnesses" and "unread" as find_all.py gives them, "sessions" the count of
sessions read, "unreadable" the paths of those that could not be, and one
"files" entry per tracked file, 0 reads included, sorted by path.
"""

import argparse
import datetime as dt
import os
import shlex
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
# `python3 -I` leaves the script's folder off sys.path, so it goes on it here.
sys.path.insert(0, HERE)
import adapter_lib as lib  # noqa: E402  # adapter_lib imports only after the sys.path line above

find_all = lib.load("find_all", os.path.join(HERE, "find_all.py"))

WINDOW_DAYS = 30
SPLIT = ("\n", "&&", "||", ";", "|")


def git(root: str, *args: str) -> str:
    return subprocess.run(["git", "-C", root, *args], capture_output=True, text=True, check=True).stdout


def shell_reads(command: str, folder: str) -> list[str]:
    """The absolute paths a shell command reads with cat."""
    parts = [command]
    for sep in SPLIT:
        parts = [q for p in parts for q in p.split(sep)]
    out = []
    for part in parts:
        try:
            words = shlex.split(part)
        except ValueError:
            # A quoted line split at a newline or a `;` is not a read.
            continue
        if not words:
            continue
        if words[0] == "cd" and len(words) > 1:
            folder = os.path.join(folder, words[1])
        elif words[0] == "cat":
            out += [os.path.join(folder, w) for w in words[1:] if not w.startswith("-")]
    return out


class Repo:
    """The tracked files of one repo, and the map from a path on disk to one."""

    def __init__(self, root: str):
        self.root = os.path.realpath(root)
        self.files = set(git(self.root, "ls-files", "-z").split("\0")) - {""}

    def place(self, path: str) -> str | None:
        """The path from the repo root of a folder or file at path, or None
        when it is outside the repo."""
        real = os.path.realpath(os.path.expanduser(path))
        if real == self.root:
            return ""
        if real.startswith(self.root + os.sep):
            return real[len(self.root) + 1:]
        return None

    def file(self, path: str) -> str | None:
        rel = self.place(path)
        return rel if rel in self.files else None


def session_reads(h, row: dict, repo: Repo) -> set[str]:
    """The tracked files one session read."""
    u = h.uses(row["path"])
    paths = list(u.reads)
    for command, folder in u.commands:
        paths += shell_reads(command, folder)
    return {f for f in (repo.file(p) for p in paths) if f}


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--root", help="the repo; default: the git top folder of the current folder")
    ap.add_argument("--since", type=dt.date.fromisoformat, help="first day, YYYY-MM-DD; default: 30 days back")
    ap.add_argument("--until", type=dt.date.fromisoformat, help="last day, YYYY-MM-DD")
    args = ap.parse_args()
    root = args.root or git(os.getcwd(), "rev-parse", "--show-toplevel").strip()
    since = args.since or dt.date.today() - dt.timedelta(days=WINDOW_DAYS)
    repo = Repo(root)

    found = find_all.collect(lib.Scope(None, True, since, args.until), "", [])
    harness = {h.name: h for h in find_all.adapters()}
    reads = {f: 0 for f in repo.files}
    sessions, unreadable = 0, []
    for row in found["sessions"]:
        if row.get("unreadable") or not row.get("path"):
            unreadable.append(row.get("path"))
            continue
        if repo.place(row.get("cwd") or "") is None:
            continue
        try:
            files = session_reads(harness[row["harness"]], row, repo)
        except (OSError, ValueError) as e:
            unreadable.append(row["path"])
            print(f"warn: {row['path']}: {e}", file=sys.stderr)
            continue
        sessions += 1
        for f in files:
            reads[f] += 1

    lib.print_json({
        "since": since.isoformat(),
        "until": args.until.isoformat() if args.until else None,
        "harnesses": found["harnesses"],
        "unread": found["unread"],
        "sessions": sessions,
        "unreadable": unreadable,
        "files": [{"path": f, "reads": reads[f]} for f in sorted(reads)],
        "skills": [],
    })


if __name__ == "__main__":
    main()
