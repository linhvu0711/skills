#!/usr/bin/env python3
"""label_store.py: the Label store, each open issue's labels on this computer.

Skills write an issue's labels only here and read them only from here; no
label goes to GitHub. The first read of a repo copies our labels from its
open GitHub issues once. The first read of each later day asks GitHub which
stored issues are closed and drops them; a sweep that fails warns, and the
next read tries again.

Usage:
  label_store.py show <owner/repo> [<n>...]
      One JSON line, each issue by number with its names, `[]` for one the
      store lacks; with no number, every stored issue of the repo.
  label_store.py add <owner/repo> <n> <label>... [--remove <label>]...
      Takes off each --remove name, then adds each name. A size, difficulty,
      type, or priority name takes the place of the issue's name in that group.
      Prints the issue as show does.
  label_store.py set <owner/repo> <n> [<label>...]
      Makes the issue's names exactly the ones given; none clears it.
  label_store.py remove <owner/repo> <n> <label>...
      Takes each name off.

The names are fixed: NAMES below. A name is matched case folded and kept as
NAMES spells it. An unknown name, or two names of one group in set or add,
exits 2 before the store is read.

The store, one JSON file for every repo:
  {"<owner/repo, lower case>": {"imported": "YYYY-MM-DD", "swept": "YYYY-MM-DD",
                                 "issues": {"<n>": ["<name>", ...]}}}
An issue with no label has no key.

Env:
  GH_LABEL_STORE        the store's path; default ~/.config/gh-issues/labels.json
  GH_LABEL_STORE_TODAY  the day, YYYY-MM-DD; default today. Tests set it.

Every write takes `<store>.lock`, waits up to 5 s for it, and reads the store
again under it, so two writes at once both land. GitHub calls run before the
lock. A sweep drops an issue only when no other write swept that day and the
issue's names are still the ones it read.

Exit: 0 done; 1 stop, with `stop: <why>` on stderr (a store that is not one,
gh that fails, a busy lock); 2 a wrong command line.
"""

import argparse
import fcntl
import importlib.util
import json
import os
import re
import shutil
import sys
import tempfile
import time

# Loaded by path: `python3 -I` leaves the script's folder off sys.path.
_spec = importlib.util.spec_from_file_location("gh", os.path.join(os.path.dirname(os.path.realpath(__file__)), "gh.py"))
GH = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(GH)

NAMES = [
    "seed", "bug", "manual", "waiting", "ready-to-build",
    "p0", "p1", "p2", "p3",
    "size/XS", "size/S", "size/M", "size/L", "size/XL", "size/XXL",
    "difficulty/easy", "difficulty/medium", "difficulty/hard",
    "type/feat", "type/fix", "type/docs", "type/refactor", "type/perf", "type/test", "type/chore", "type/spike",
]
BY_FOLD = {n.casefold(): n for n in NAMES}
WAIT = 5
# One line per open issue, pull requests left out, on every page.
IMPORT_JQ = ".[] | select(.pull_request == null) | [.number, [.labels[].name]] | @json"


def group(name):
    if name.startswith("size/"):
        return "size"
    if name.startswith("difficulty/"):
        return "difficulty"
    if name.startswith("type/"):
        return "type"
    if re.fullmatch(r"p[0-3]", name):
        return "priority"
    return None


def known(parser, raw):
    """The label as NAMES spells it; refuses an unknown name."""
    name = BY_FOLD.get(raw.casefold())
    if name is None:
        parser.error(f"unknown label {raw}; the names are {', '.join(NAMES)}")
    return name


def names_arg(parser, given):
    """The given labels as NAMES spells them; refuses an unknown name or two of one group."""
    names, seen = [], {}
    for raw in given:
        name = known(parser, raw)
        g = group(name)
        if g and g in seen and seen[g] != name:
            parser.error(f"two {g} labels: {seen[g]} and {name}; name one")
        if g:
            seen[g] = name
        names.append(name)
    return names


def check(data):
    if not isinstance(data, dict):
        raise ValueError("the top level is not an object")
    for repo, rec in data.items():
        if not (isinstance(rec, dict) and isinstance(rec.get("imported"), str)
                and isinstance(rec.get("swept"), str) and isinstance(rec.get("issues"), dict)):
            raise ValueError(f"{repo} is not a repo record")
        for n, names in rec["issues"].items():
            if not (isinstance(names, list) and all(isinstance(x, str) for x in names)):
                raise ValueError(f"{repo} #{n} is not a list of names")


def read(path):
    if not os.path.exists(path):
        return {}
    try:
        with open(path) as f:
            data = json.load(f)
        check(data)
    except (ValueError, OSError) as e:
        sys.exit(f"stop: {path} is not a label store: {e}; fix it or move it away, then run again")
    return data


def save(path, data):
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=os.path.basename(path) + ".")
    try:
        with os.fdopen(fd, "w") as f:
            json.dump(data, f, indent=2, sort_keys=True)
            f.write("\n")
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


def lock(path):
    lock_path = path + ".lock"
    fd = os.open(lock_path, os.O_RDWR | os.O_CREAT, 0o644)
    deadline = time.monotonic() + WAIT
    said = False
    while True:
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return fd
        except BlockingIOError:
            if not said:
                print(f"waiting for {lock_path}, held by another write", file=sys.stderr, flush=True)
                said = True
            if time.monotonic() >= deadline:
                os.close(fd)
                sys.exit(f"stop: the label store is busy: {lock_path} is held by another write; try again")
            time.sleep(0.1)


def gh(*args):
    if not shutil.which("gh"):
        sys.exit("stop: gh is not installed")
    return GH.run(*args)


def import_labels(repo):
    """Our labels on the repo's open issues, by number."""
    try:
        out = gh("api", f"repos/{repo}/issues?state=open&per_page=100", "--paginate", "--jq", IMPORT_JQ)
    except GH.GhError as e:
        sys.exit(f"stop: could not import the labels of {repo}: {e}")
    issues = {}
    for line in out.splitlines():
        if not line.strip():
            continue
        n, labels = json.loads(line)
        names = sorted({BY_FOLD[x.casefold()] for x in labels if x.casefold() in BY_FOLD})
        if names:
            issues[str(n)] = names
    return issues


def sweep(repo, rec, day):
    """The stored issues GitHub gives as closed, by number with the names read;
    None when the repo was swept today, has no stored issue, or the call fails."""
    if rec["swept"] == day or not rec["issues"]:
        return None
    owner, name = repo.split("/")
    q = " ".join(f"i{n}: issue(number: {n}) {{ state }}" for n in rec["issues"])
    try:
        out = gh("api", "graphql",
                 "-f", f"query=query($o: String!, $r: String!) {{ repository(owner: $o, name: $r) {{ {q} }} }}",
                 "-F", f"o={owner}", "-F", f"r={name}")
    except GH.GhError as e:
        print(f"warn: could not sweep {repo}: {e}; the next read tries again", file=sys.stderr)
        return None
    got = json.loads(out)["data"]["repository"]
    return {n: names for n, names in rec["issues"].items()
            if (got.get(f"i{n}") or {}).get("state") == "CLOSED"}


def add(names, adds, removes):
    out = set(names) - set(removes)
    for name in adds:
        g = group(name)
        if g:
            out = {x for x in out if group(x) != g}
        out.add(name)
    return sorted(out)


def shown(issues, numbers):
    if not numbers:
        numbers = sorted(int(n) for n in issues)
    return json.dumps({str(n): issues.get(str(n), []) for n in numbers}, separators=(",", ":"))


def main():
    ap = argparse.ArgumentParser(prog="label_store.py")
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("show")
    s.add_argument("repo")
    s.add_argument("numbers", nargs="*", type=int)
    a = sub.add_parser("add")
    a.add_argument("repo")
    a.add_argument("number", type=int)
    a.add_argument("labels", nargs="+")
    a.add_argument("--remove", action="append", default=[])
    st = sub.add_parser("set")
    st.add_argument("repo")
    st.add_argument("number", type=int)
    st.add_argument("labels", nargs="*")
    r = sub.add_parser("remove")
    r.add_argument("repo")
    r.add_argument("number", type=int)
    r.add_argument("labels", nargs="+")
    args = ap.parse_args()

    if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", args.repo):
        ap.error(f"the repo must be owner/repo, got: {args.repo}")
    repo = args.repo.lower()
    adds = removes = []
    if args.cmd in ("add", "set"):
        adds = names_arg(ap, args.labels)
    if args.cmd == "add":
        removes = names_arg(ap, args.remove)
    if args.cmd == "remove":
        # Two names of one group may both come off.
        removes = [known(ap, x) for x in args.labels]

    path = os.environ.get("GH_LABEL_STORE") or os.path.expanduser("~/.config/gh-issues/labels.json")
    day = os.environ.get("GH_LABEL_STORE_TODAY") or time.strftime("%Y-%m-%d")

    while True:
        data = read(path)
        imported = None if repo in data else import_labels(repo)
        closed = None if imported is not None else sweep(repo, data[repo], day)
        if args.cmd == "show" and imported is None and closed is None:
            print(shown(data[repo]["issues"], args.numbers))
            return

        os.makedirs(os.path.dirname(path), exist_ok=True)
        fd = lock(path)
        try:
            data = read(path)
            if repo not in data:
                if imported is None:
                    # The store lost the repo since the first read: import again.
                    continue
                data[repo] = {"imported": day, "swept": day, "issues": imported}
            issues = data[repo]["issues"]
            # Another write swept since our read: its sweep stands.
            if closed is not None and data[repo]["swept"] != day:
                for n, names in closed.items():
                    if issues.get(n) == names:
                        del issues[n]
                data[repo]["swept"] = day
            if args.cmd != "show":
                key = str(args.number)
                names = add([] if args.cmd == "set" else issues.get(key, []), adds, removes)
                if names:
                    issues[key] = names
                else:
                    issues.pop(key, None)
            save(path, data)
        finally:
            os.close(fd)
        break

    numbers = args.numbers if args.cmd == "show" else [args.number]
    print(shown(issues, numbers))


if __name__ == "__main__":
    main()
