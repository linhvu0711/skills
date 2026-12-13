#!/usr/bin/env python3
"""Print the size of the diff from a base to HEAD: XS, S, M, L, XL, or XXL.

Usage:
  size.py <base>
      Run it in the checkout. <base> is a commit or a branch, as
      origin/main; the diff is <base>...HEAD, from their merge base.
  size.py --lines <n>
      The size of n changed lines; reads no git.

The count is the changed lines, added and removed. Test files count only
when nothing else changed. Lines whose only change is whitespace, blank
lines, lockfiles, and files .gitattributes marks linguist-generated count 0.
The scale is the one in size.md: XS 0-9, S 10-29, M 30-99, L 100-499,
XL 500-999, XXL 1000 or more.

This file runs alone: the cloud handoff rules paste it whole, so it imports
nothing from this repo.
"""

import argparse
import codecs
import fnmatch
import os
import shutil
import subprocess
import sys

LOCKFILES = {
    "package-lock.json", "pnpm-lock.yaml", "npm-shrinkwrap.json", "bun.lockb",
    "go.sum", "packages.lock.json", "Package.resolved", "conda-lock.yml",
    "pylock.toml",
}
LOCK_PATTERNS = ("*.lock", "*.lockfile", "pylock.*.toml")
TEST_FOLDERS = {"test", "tests", "__tests__"}
TEST_PATTERNS = ("*.test.*", "*.spec.*", "*.browser.*", "*.integration.*", "*.e2e.*")
SCALE = ((10, "XS"), (30, "S"), (100, "M"), (500, "L"), (1000, "XL"))


# A changed line can hold any bytes, as from a Latin-1 file; surrogateescape
# reads them without a crash and gives a path back to git unchanged. Bytes,
# not text mode, since text mode turns a carriage return in a name into \n.
def run(args, stdin=None):
    r = subprocess.run(args, input=None if stdin is None else stdin.encode("utf-8", "surrogateescape"),
                       capture_output=True)
    r.stdout, r.stderr = (b.decode("utf-8", "surrogateescape") for b in (r.stdout, r.stderr))
    return r


def git(*args):
    return run(["git", *args])


def is_lockfile(path):
    name = os.path.basename(path)
    return name in LOCKFILES or any(fnmatch.fnmatch(name, p) for p in LOCK_PATTERNS)


def is_test(path):
    parts = path.split("/")
    return bool(TEST_FOLDERS.intersection(parts[:-1])) or any(fnmatch.fnmatch(parts[-1], p) for p in TEST_PATTERNS)


def header_path(rest, side):
    """The path of a `--- ` or `+++ ` line, or None for /dev/null.

    git puts a name with a quote, a backslash, or a control byte in C quotes,
    and ends a name that holds a space with a tab.
    """
    if rest.startswith('"'):
        raw = rest[1:rest.rindex('"')].encode("utf-8", "surrogateescape")
        rest = codecs.escape_decode(raw)[0].decode("utf-8", "surrogateescape")
    elif rest.endswith("\t"):
        rest = rest[:-1]
    return rest[2:] if rest.startswith(side + "/") else None


def changed_lines(base):
    """Changed lines per file path, from the -U0 patch.

    --ignore-blank-lines keeps a blank line that sits in a hunk with a real
    change, so blank lines are skipped here too.
    """
    r = git("-c", "core.quotePath=false", "diff", "-U0", "-w", "--ignore-blank-lines", "-M",
            "--no-color", "--no-ext-diff", "--no-textconv", "--src-prefix=a/", "--dst-prefix=b/",
            f"{base}...HEAD")
    if r.returncode != 0:
        sys.exit(f"stop: git diff failed: {r.stderr.strip()}")
    counts = {}
    path, old, in_hunk = None, None, False
    for line in r.stdout.split("\n"):
        if line.startswith("diff --git "):
            path, old, in_hunk = None, None, False
        elif not in_hunk and line.startswith("--- "):
            old = header_path(line[4:], "a")
        elif not in_hunk and line.startswith("+++ "):
            path = header_path(line[4:], "b") or old
        elif line.startswith("@@"):
            in_hunk = True
        elif in_hunk and line[:1] in ("+", "-") and line[1:].strip() and path:
            counts[path] = counts.get(path, 0) + 1
    return counts


def generated(paths):
    if not paths:
        return set()
    r = run(["git", "check-attr", "-z", "--stdin", "linguist-generated"], "\0".join(paths) + "\0")
    if r.returncode != 0:
        sys.exit(f"stop: git check-attr failed: {r.stderr.strip()}")
    f = r.stdout.split("\0")
    return {f[i] for i in range(0, len(f) - 2, 3) if f[i + 2] in ("set", "true")}


def size_of(n):
    for limit, name in SCALE:
        if n < limit:
            return name
    return "XXL"


def main():
    ap = argparse.ArgumentParser(description="Print the size of the diff from a base to HEAD.")
    ap.add_argument("base", nargs="?", help="a commit or branch, as origin/main")
    ap.add_argument("--lines", type=int, help="print the size of this many changed lines")
    a = ap.parse_args()
    if a.lines is not None:
        print(size_of(a.lines))
        return
    if a.base is None:
        ap.error("give a base, or --lines <n>")
    if not shutil.which("git"):
        sys.exit("stop: git not found; install git")
    if git("rev-parse", "--is-inside-work-tree").returncode != 0:
        sys.exit("stop: not inside a git checkout; run it from the PR's checkout")
    if git("rev-parse", "--verify", "--quiet", f"{a.base}^{{commit}}").returncode != 0:
        sys.exit(f"stop: base {a.base} not found; fetch it first, as git fetch origin <branch>")
    counts = changed_lines(a.base)
    skip = generated(list(counts))
    code = tests = 0
    for path, n in counts.items():
        if path in skip or is_lockfile(path):
            continue
        if is_test(path):
            tests += n
        else:
            code += n
    print(size_of(code or tests))


if __name__ == "__main__":
    main()
