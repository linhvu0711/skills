#!/usr/bin/env python3
"""Antigravity's adapter: find and extract, per ../adapter_lib.py.

Reads the chats in store.folders() through find_session.py and
extract_session.py, next to this file.
"""

import os
import sys

here = os.path.dirname(os.path.abspath(__file__))
# `python3 -I` leaves the script's folder off sys.path, so the sessions folder goes on it here.
sys.path.insert(0, os.path.dirname(here))
import adapter_lib as lib  # noqa: E402  # adapter_lib imports only after the sys.path line above

store = lib.load("store", os.path.join(here, "store.py"))


def find(scope, query):
    # Loaded when a find runs: a broken finder is then this harness's find
    # error, and extract never loads it.
    finder = lib.load(f"{os.path.basename(here)}_find_session", os.path.join(here, "find_session.py"))
    return finder.find(scope, query)


HARNESS = lib.Harness(
    name=os.path.basename(here),
    label="Antigravity",
    # No listing here: find-all loads every adapter before any find, so a
    # folder that cannot be listed must fail in find, as this harness's error.
    data=store.roots(),
    find=find,
    extractor=os.path.join(here, "extract_session.py"),
    extract_flags=(),
)


if __name__ == "__main__":
    raise SystemExit(lib.main(HARNESS))
