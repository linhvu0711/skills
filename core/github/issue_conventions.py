#!/usr/bin/env python3
"""Per-repo issue conventions, for every skill that files or reads issues:
how a repo writes an issue's title. Labels live in the Label store,
label_store.py, and their names are fixed there, so nothing here names one.

Two stores, one per kind of fact. An env var moves each one.

  Issue types: $GH_ISSUE_STORE or ~/.config/gh-issues/issue-conventions.json
    { "owner/repo": {
        "style": "bracket" | "colon",        # "[FEAT] title" or "feat: title"
        "words": {"fix": "bug"},             # type word the repo uses when it differs from ours
        "learned_at": "YYYY-MM-DD" } }

  Seed (how a repo titles a capture seed or bug):
    $CAPTURE_STORE or ~/.config/capture/conventions.json
    { "owner/repo": {"prefix": "...", "sampled": N, "learned_at": "YYYY-MM-DD"} }

An entry saved before holds more keys, such as label names; get and seed-get
print only the keys above.

Usage:
  issue_conventions.py get <owner/repo>
      The issue type entry as JSON (exit 0), or "MISS" (exit 3).
  issue_conventions.py set <owner/repo> --style bracket|colon [--word fix=bug ...]
  issue_conventions.py forget <owner/repo>
      Remove the issue type entry.
  issue_conventions.py seed-get <owner/repo>
      The seed entry as JSON (exit 0), or "MISS" (exit 3).
  issue_conventions.py seed-set <owner/repo> --prefix P [--sampled N]
      Save the seed entry. Prints it.
  issue_conventions.py seed-forget <owner/repo>
      Remove the repo's seed entry. Always exits 0.

A corrupt store is moved aside to <name>.bak-<timestamp> and treated as
empty, so a bad file never blocks a caller.
"""
import argparse
import json
import os
import sys
import tempfile
import time

STORE = os.environ.get("GH_ISSUE_STORE") or os.path.expanduser(
    "~/.config/gh-issues/issue-conventions.json"
)
SEED_STORE = os.environ.get("CAPTURE_STORE") or os.path.expanduser(
    "~/.config/capture/conventions.json"
)
# The keys get and seed-get print; an entry saved before may hold more.
TYPE_KEYS = ("style", "words", "learned_at")
SEED_KEYS = ("prefix", "sampled", "learned_at")


def load(store):
    if not os.path.exists(store):
        return {}
    try:
        with open(store) as f:
            data = json.load(f)
        if not isinstance(data, dict):
            raise ValueError("top level is not an object")
        return data
    except (ValueError, OSError) as e:
        bak = f"{store}.bak-{int(time.time())}"
        try:
            os.replace(store, bak)
            print(f"warning: store was corrupt ({e}); moved to {bak}", file=sys.stderr)
        except OSError:
            print(f"warning: store was corrupt ({e}) and could not be moved", file=sys.stderr)
        return {}


def save(store, data):
    os.makedirs(os.path.dirname(store), exist_ok=True)
    # A name of its own, so a save that runs at the same time keeps its file.
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(store), prefix=os.path.basename(store) + ".")
    try:
        with os.fdopen(fd, "w") as f:
            json.dump(data, f, indent=2, sort_keys=True)
            f.write("\n")
        os.replace(tmp, store)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


def show(entry, keys):
    print(json.dumps({k: entry[k] for k in keys if k in entry}, indent=2, sort_keys=True))


def miss():
    print("MISS")
    sys.exit(3)


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)

    sub.add_parser("get").add_argument("repo")

    s = sub.add_parser("set")
    s.add_argument("repo")
    s.add_argument("--style", required=True, choices=("bracket", "colon"))
    s.add_argument("--word", action="append", default=[],
                   help="type=repo_word, e.g. fix=bug. Repeatable.")

    sub.add_parser("forget").add_argument("repo")

    sub.add_parser("seed-get").add_argument("repo")

    ss = sub.add_parser("seed-set")
    ss.add_argument("repo")
    ss.add_argument("--prefix", required=True, help='e.g. "[seed] " or "seed: "')
    ss.add_argument("--sampled", type=int, default=0, help="issues inspected when learning")

    sub.add_parser("seed-forget").add_argument("repo")

    a = ap.parse_args()
    repo = a.repo.strip().lower()

    if a.cmd == "get":
        entry = load(STORE).get(repo)
        if not entry:
            miss()
        show(entry, TYPE_KEYS)
        return

    if a.cmd == "set":
        words = {}
        for w in a.word:
            k, _, v = w.partition("=")
            if not k or not v:
                ap.error(f"--word needs type=word, got {w!r}")
            words[k] = v
        data = load(STORE)
        data[repo] = {
            "style": a.style,
            "words": words,
            "learned_at": time.strftime("%Y-%m-%d"),
        }
        save(STORE, data)
        show(data[repo], TYPE_KEYS)
        return

    if a.cmd == "forget":
        data = load(STORE)
        if repo in data:
            del data[repo]
            save(STORE, data)
            print(f"forgot {repo}")
        else:
            print(f"nothing saved for {repo}")
        return

    if a.cmd == "seed-get":
        seed = load(SEED_STORE).get(repo)
        if not seed:
            miss()
        show(seed, SEED_KEYS)
        return

    if a.cmd == "seed-set":
        seeds = load(SEED_STORE)
        seeds[repo] = {
            "prefix": a.prefix,
            "sampled": a.sampled,
            "learned_at": time.strftime("%Y-%m-%d"),
        }
        save(SEED_STORE, seeds)
        show(seeds[repo], SEED_KEYS)
        return

    if a.cmd == "seed-forget":
        data = load(SEED_STORE)
        if repo in data:
            del data[repo]
            save(SEED_STORE, data)
            print(f"forgot {repo}")
        else:
            print(f"nothing saved for {repo}")


if __name__ == "__main__":
    main()
