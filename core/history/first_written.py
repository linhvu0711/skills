#!/usr/bin/env python3
"""Tag each line old or new against the span start commit of an audit run.

    first_written.py <span-start> <file>[:<start>[-<end>]]...

Run it from the repo's top folder. For each line it finds the commit that
first wrote it: `git blame -w -M -C -C` on the whole file follows the line
through moves and copies. A line is old when that commit is the span start
or comes before it, by commit order, not by date; else it is new. A line not
committed yet, or in a file HEAD does not have, is new. One line out per
line in:

    <file>:<line>	<old|new>	<first 7 of the commit, or ->

A file not on disk, or a line past the end of the file on disk: prints
`No such code: <target>` and exits 2, before any line is dated.
"""
import argparse
import importlib.util
import os
import subprocess
import sys

# Loaded by path, as trail.py loads gh.py: `python3 -I` leaves the script's folder off sys.path.
_spec = importlib.util.spec_from_file_location("trail", os.path.join(os.path.dirname(os.path.realpath(__file__)), "trail.py"))
TRAIL = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(TRAIL)

UNCOMMITTED = "0" * 40

_blames = {}


def blame(path, rev=None):
    """Each line of path at rev, or on disk when rev is None, as (commit, file, line, text) in the commit that wrote it.
    Whole files, since blame counts a move only when its block holds about 40 letters, more than most single lines."""
    key = (path, rev)
    if key not in _blames:
        out = TRAIL.git("blame", "-w", "-M", "-C", "-C", "--line-porcelain", *([rev] if rev else []), "--", path)
        rows, head = [], None
        for line in out.splitlines():
            if head is None:
                sha, orig = line.split()[:2]
                head = [sha, path, int(orig)]
            elif line.startswith("filename "):
                head[1] = line[len("filename "):]
            elif line.startswith("\t"):
                rows.append((head[0], head[1], head[2], line[1:]))
                head = None
        _blames[key] = rows
    return _blames[key]


def first_written(path, line, span):
    """(old or new, the first 7 of the commit that first wrote the line, or -)."""
    sha = blame(path)[line - 1][0]
    if sha == UNCOMMITTED:
        return "new", "-"
    if subprocess.run(["git", "merge-base", "--is-ancestor", sha, span]).returncode == 0:
        return "old", sha[:7]
    return "new", sha[:7]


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
