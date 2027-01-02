#!/usr/bin/env python3
"""Claude Code's adapter: every function of ../adapter_lib.py's Harness.

Reads ~/.claude/projects/ through find_sessions.py and extract_session.py,
next to this file.
"""

import os
import sys

here = os.path.dirname(os.path.abspath(__file__))
# `python3 -I` leaves the script's folder off sys.path, so the sessions folder goes on it here.
sys.path.insert(0, os.path.dirname(here))
import adapter_lib as lib  # noqa: E402  # adapter_lib imports only after the sys.path line above


HARNESS = lib.Harness(
    name=os.path.basename(here),
    label="Claude Code",
    data=[os.path.expanduser("~/.claude/projects")],
    find=lib.late(here, "find_sessions.py", "find"),
    extract=lib.late(here, "extract_session.py", "extract"),
    uses=lib.late(here, "uses.py", "uses"),
    waits=lib.late(here, "uses.py", "waits"),
    spend=lib.late(here, "spend.py", "spend"),
    skill_dirs=[os.path.expanduser("~/.claude/skills")],
)


if __name__ == "__main__":
    raise SystemExit(lib.main(HARNESS))
