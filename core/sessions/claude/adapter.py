#!/usr/bin/env python3
"""Claude Code's adapter: find, extract, and uses, per ../adapter_lib.py.

Reads ~/.claude/projects/ through find_sessions.py and extract_session.py,
next to this file.
"""

import os
import sys

here = os.path.dirname(os.path.abspath(__file__))
# `python3 -I` leaves the script's folder off sys.path, so the sessions folder goes on it here.
sys.path.insert(0, os.path.dirname(here))
import adapter_lib as lib  # noqa: E402  # adapter_lib imports only after the sys.path line above


def find(scope, query):
    # Loaded when a find runs: a broken finder is then this harness's find
    # error, and extract never loads it.
    finder = lib.load(f"{os.path.basename(here)}_find_sessions", os.path.join(here, "find_sessions.py"))
    return finder.find(scope, query)


def uses(path):
    # Loaded when a count runs, as the finder is.
    reader = lib.load(f"{os.path.basename(here)}_uses", os.path.join(here, "uses.py"))
    return reader.uses(path)


HARNESS = lib.Harness(
    name=os.path.basename(here),
    label="Claude Code",
    data=[os.path.expanduser("~/.claude/projects")],
    find=find,
    extractor=os.path.join(here, "extract_session.py"),
    extract_flags=("--summary", "--after-compact", "--max-result-chars"),
    uses=uses,
    skill_dirs=[os.path.expanduser("~/.claude/skills")],
)


if __name__ == "__main__":
    raise SystemExit(lib.main(HARNESS))
