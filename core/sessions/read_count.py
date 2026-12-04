#!/usr/bin/env python3
"""How many sessions read each file of a repo, across every harness.

Every installed harness's sessions of every project in the window are read
through its adapter's uses(path), with its helper agents' logs: the files a
read tool opened, and the files a shell command read with cat, head, or sed -n.
A path counts for a file of the repo when its real path is that tracked file,
in the repo, in a live worktree of it, or in the folder checkout.sh keeps its
worktrees in, one branch folder deep. A session and its helpers count once per
file, and only when the session ran in the repo or one of those worktrees.
A skill, the folder of a tracked SKILL.md, runs in a session when the
harness's own sign names it, or when the session read its SKILL.md.

    read_count.py [--root R] [--since D] [--until D]

--root defaults to the git top folder of the current folder, and --since to
30 days before today. Prints {"since", "until", "harnesses", "unread",
"sessions", "unreadable", "files": [{"path", "reads"}], "skills": [{"name",
"runs"}]}, with "harnesses" and "unread" as find_all.py gives them,
"sessions" the count of sessions read, "unreadable" the paths of those that
could not be, one "files" entry per tracked file, 0 reads included, sorted by
path, and one "skills" entry per skill, sorted by name.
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
CHECKOUT = os.path.join(HERE, "..", "git", "checkout.sh")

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
        elif words[0] == "head":
            args = [w for i, w in enumerate(words[1:], 1) if not w.startswith("-") and words[i - 1] != "-n"]
            out += [os.path.join(folder, w) for w in args]
        elif words[0] == "sed" and "-n" in words:
            args = [w for w in words[1:] if not w.startswith("-")]
            out += [os.path.join(folder, w) for w in args[1:]]
    return out


def checkout(*args: str) -> str | None:
    """checkout.sh's output, or None when it stops, as on a repo with no GitHub origin."""
    done = subprocess.run(["bash", CHECKOUT, *args], capture_output=True, text=True)
    return done.stdout if done.returncode == 0 else None


class Repo:
    """The tracked files of one repo, and the map from a path on disk to one."""

    def __init__(self, root: str):
        self.root = os.path.realpath(root)
        self.files = set(git(self.root, "ls-files", "-z").split("\0")) - {""}
        listed = checkout("worktrees", self.root) or ""
        self.trees = [os.path.realpath(line.split("WORKTREE=", 1)[1]) for line in listed.splitlines() if "WORKTREE=" in line]
        slug = (checkout("slug", self.root) or "").strip()
        held = (checkout("folder", slug) or "").strip() if slug else ""
        self.held = os.path.realpath(held) if held else None

    def place(self, path: str) -> str | None:
        """The path from the repo root of a folder or file at path, in the
        repo or one of its worktrees, or None when it is in none of them."""
        real = os.path.realpath(os.path.expanduser(path))
        for top in [self.root, *self.trees]:
            if real == top:
                return ""
            if real.startswith(top + os.sep):
                return real[len(top) + 1:]
        if self.held and real.startswith(self.held + os.sep):
            branch, _, rest = real[len(self.held) + 1:].partition(os.sep)
            return rest if branch else None
        return None

    def file(self, path: str) -> str | None:
        rel = self.place(path)
        return rel if rel in self.files else None


def session_uses(h, row: dict, repo: Repo) -> tuple[set[str], set[str]]:
    """The tracked files one session and its helper agents read, and the
    skills they ran by the harness's own sign."""
    paths, skills = [], set()
    for log in [row["path"], *row.get("subagents", [])]:
        u = h.uses(log)
        paths += u.reads
        skills |= u.skills
        for command, folder in u.commands:
            paths += shell_reads(command, folder)
    return {f for f in (repo.file(p) for p in paths) if f}, skills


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
    skill_md = {os.path.basename(os.path.dirname(f)): f for f in repo.files if os.path.basename(f) == "SKILL.md" and os.sep in f}
    runs = {name: 0 for name in skill_md}
    sessions, unreadable = 0, []
    for row in found["sessions"]:
        if row.get("unreadable") or not row.get("path"):
            unreadable.append(row.get("path"))
            continue
        if repo.place(row.get("cwd") or "") is None:
            continue
        try:
            files, skills = session_uses(harness[row["harness"]], row, repo)
        except (OSError, ValueError) as e:
            unreadable.append(row["path"])
            print(f"warn: {row['path']}: {e}", file=sys.stderr)
            continue
        sessions += 1
        for f in files:
            reads[f] += 1
        for name, md in skill_md.items():
            if name in skills or md in files:
                runs[name] += 1

    lib.print_json({
        "since": since.isoformat(),
        "until": args.until.isoformat() if args.until else None,
        "harnesses": found["harnesses"],
        "unread": found["unread"],
        "sessions": sessions,
        "unreadable": unreadable,
        "files": [{"path": f, "reads": reads[f]} for f in sorted(reads)],
        "skills": [{"name": n, "runs": runs[n]} for n in sorted(runs)],
    })


if __name__ == "__main__":
    main()
