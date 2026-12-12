#!/usr/bin/env python3
"""Tag each line old or new against the span start commit of an audit run.

    first_written.py <span-start> <file>[:<start>[-<end>]]...

Run it from the repo's top folder. For each line it finds the commit that
first wrote it: `git blame -w -M -C -C` on the whole file follows the line
through moves and copies. A line is old when that commit is the span start
or comes before it, by commit order, not by date; else it is new. A line not
committed yet, or in a file HEAD does not have, is new. A commit in the span
that edited the line does not count when the line it replaced shares at
least half the words of the longer of the two: the trace goes on from that
line, so a small edit keeps the line old. One line out per
line in:

    <file>:<line>	<old|new>	<first 7 of the commit, or ->

A file not on disk, or a line past the end of the file on disk: prints
`No such code: <target>` and exits 2, before any line is dated.
"""
import argparse
import collections
import importlib.util
import os
import re
import subprocess
import sys

# Loaded by path, as trail.py loads gh.py: `python3 -I` leaves the script's folder off sys.path.
_spec = importlib.util.spec_from_file_location("trail", os.path.join(os.path.dirname(os.path.realpath(__file__)), "trail.py"))
TRAIL = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(TRAIL)

UNCOMMITTED = "0" * 40
WORD = re.compile(r"\w+")

_blames = {}
_pairs = {}


def blame(path, rev=None):
    """Each line of path at rev, or on disk when rev is None, as (commit, file, line) in the commit that wrote it.
    Whole files, since blame counts a move only when its block holds about 40 letters, more than most single lines."""
    key = (path, rev)
    if key not in _blames:
        out = TRAIL.git("-c", "core.quotePath=false", "blame", "-w", "-M", "-C", "-C", "--line-porcelain", *([rev] if rev else []), "--", path)
        rows, head = [], None
        for line in out.splitlines():
            if head is None:
                sha, orig = line.split()[:2]
                head = [sha, path, int(orig)]
            elif line.startswith("filename "):
                head[1] = line[len("filename "):]
            elif line.startswith("\t"):
                rows.append(tuple(head))
                head = None
        _blames[key] = rows
    return _blames[key]


def replaced(sha, path, line):
    """The line commit sha changed into line of path, as (file, line, text) before sha, or None."""
    if sha not in _pairs:
        _pairs[sha] = pairs(sha)
    return _pairs[sha].get((path, line))


def pairs(sha):
    """Each line commit sha changed, as (file, line) after sha, to the line it replaced, as (file, line, text) before.
    In a hunk, an added and a removed line pair when they share at least half their words, the closest pairs first,
    and each line pairs once, so one old line cannot make two new ones old."""
    hunks, old, new, in_header = [], None, None, False
    for row in TRAIL.git("-c", "core.quotePath=false", "show", "--format=", "--first-parent", "-m", "-U0",
                         "-M", "-C", "--no-color", sha).splitlines():
        if row.startswith("diff --git "):
            old, new, in_header = None, None, True
        elif in_header and row.startswith("--- "):
            old = None if row == "--- /dev/null" else row[len("--- a/"):]
        elif in_header and row.startswith("+++ "):
            new = None if row == "+++ /dev/null" else row[len("+++ b/"):]
        elif row.startswith("@@ "):
            in_header = False
            m = re.match(r"@@ -(\d+)(?:,\d+)? \+(\d+)", row)
            hunks.append({"old": old, "new": new, "at": int(m[1]), "start": int(m[2]), "removed": [], "added": []})
        elif not in_header and row.startswith("-") and hunks:
            h = hunks[-1]
            h["removed"].append((h["old"], h["at"] + len(h["removed"]), row[1:]))
        elif not in_header and row.startswith("+") and hunks:
            h = hunks[-1]
            h["added"].append(((h["new"], h["start"] + len(h["added"])), row[1:]))
    out = {}
    for h in hunks:
        scores = sorted(((shared(a, r[2]), i, j) for i, (_, a) in enumerate(h["added"])
                         for j, r in enumerate(h["removed"])), key=lambda s: -s[0])
        taken = set()
        for score, i, j in scores:
            if score < 0.5:
                break
            key = h["added"][i][0]
            if key not in out and j not in taken:
                out[key] = h["removed"][j]
                taken.add(j)
    return out


def shared(a, b):
    """The words both lines hold, counted with repeats, over the longer line's word count."""
    wa, wb = collections.Counter(WORD.findall(a)), collections.Counter(WORD.findall(b))
    most = max(sum(wa.values()), sum(wb.values()))
    if not most:
        return 1.0 if a.strip() == b.strip() else 0.0
    return sum((wa & wb).values()) / most


def first_written(path, line, span):
    """(old or new, the first 7 of the commit that first wrote the line, or -).
    A span commit that edited the line is passed over when the line it replaced keeps half its words."""
    rev = None
    while True:
        sha, path, line = blame(path, rev)[line - 1]
        if sha == UNCOMMITTED:
            return "new", "-"
        if subprocess.run(["git", "merge-base", "--is-ancestor", sha, span]).returncode == 0:
            return "old", sha[:7]
        before = replaced(sha, path, line)
        if before is None:
            return "new", sha[:7]
        path, line, _ = before
        rev = sha + "^"


def main():
    ap = argparse.ArgumentParser(
        description=__doc__.splitlines()[0],
        epilog="Exits 0, or 2 with `No such code: <target>`, or 2 on a wrong command line.")
    ap.add_argument("span", help="the span start commit")
    ap.add_argument("targets", nargs="+", help="<file>[:<start>[-<end>]]")
    args = ap.parse_args()
    lines = []
    for target in args.targets:
        try:
            path, start, end = TRAIL.parse(target)
        except ValueError:
            ap.error(f"bad line range: {target}")
        disk, head = TRAIL.lines_in(path)
        if disk is None or (end or 0) > disk:
            print(f"No such code: {target}")
            sys.exit(2)
        lines += [(path, n, head is not None) for n in range(start or 1, (end or disk) + 1)]
    for path, n, held in lines:
        tag, sha = first_written(path, n, args.span) if held else ("new", "-")
        print(f"{path}:{n}\t{tag}\t{sha}")


if __name__ == "__main__":
    main()
