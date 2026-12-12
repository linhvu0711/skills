#!/usr/bin/env python3
"""Antigravity's adapter: find, extract, and uses, per ../adapter_lib.py.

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


def extract(path, options):
    # Loaded when an extract runs, as the finder is: a broken log reader is
    # then this command's error, and find never loads it.
    reader = lib.load(f"{os.path.basename(here)}_extract_session", os.path.join(here, "extract_session.py"))
    return reader.extract(path, options)


def uses(path):
    """The files a chat read and the commands it ran, from its type 132 steps."""
    out = lib.Uses([], [], set())
    chat = store.read(path)
    for name, args in chat.calls if chat else []:
        if name == "read_file" and args.get("Path"):
            out.reads.append(args["Path"])
        elif name == "run_command" and args.get("CommandLine"):
            out.commands.append((args["CommandLine"], chat.cwd))
    return out


HARNESS = lib.Harness(
    name=os.path.basename(here),
    label="Antigravity",
    # No listing here: find-all loads every adapter before any find, so a
    # folder that cannot be listed must fail in find, as this harness's error.
    data=store.roots(),
    find=find,
    extractor=os.path.join(here, "extract_session.py"),
    extract_flags=(),
    uses=uses,
    skill_dirs=[os.path.expanduser("~/.gemini/config/skills")],
)


if __name__ == "__main__":
    raise SystemExit(lib.main(HARNESS))
