#!/usr/bin/env python3
"""Codex CLI's adapter: find, extract, and uses, per ../adapter_lib.py.

Reads ~/.codex/sessions/ and ~/.codex/archived_sessions/ through
find_session.py and extract_session.py, next to this file. Headless
`codex exec` runs are left out, and a resumed session counts by its last
activity, not the day folder it started in.
"""

import os
import sys

here = os.path.dirname(os.path.abspath(__file__))
# `python3 -I` leaves the script's folder off sys.path, so the sessions folder goes on it here.
sys.path.insert(0, os.path.dirname(here))
import adapter_lib as lib  # noqa: E402  # adapter_lib imports only after the sys.path line above

rollout_io = lib.load("rollout_io", os.path.join(here, "rollout_io.py"))


def find(scope, query):
    # Loaded when a find runs: a broken finder is then this harness's find
    # error, and extract never loads it.
    finder = lib.load(f"{os.path.basename(here)}_find_session", os.path.join(here, "find_session.py"))
    return finder.find(scope, query)


def extract(path, options):
    # Loaded when an extract runs, as the finder is: a broken log reader is
    # then this command's error, and find never loads it.
    reader = lib.load(f"{os.path.basename(here)}_extract_session", os.path.join(here, "extract_session.py"))
    return reader.extract(path, options)


def uses(path):
    # Loaded when a count runs, as the finder is.
    reader = lib.load(f"{os.path.basename(here)}_uses", os.path.join(here, "uses.py"))
    return reader.uses(path)


HARNESS = lib.Harness(
    name=os.path.basename(here),
    label="Codex",
    data=rollout_io.data_folders(),
    find=find,
    extractor=os.path.join(here, "extract_session.py"),
    extract_flags=("--summary", "--max-result-chars"),
    uses=uses,
    skill_dirs=[os.path.expanduser("~/.agents/skills")],
)


if __name__ == "__main__":
    raise SystemExit(lib.main(HARNESS))
