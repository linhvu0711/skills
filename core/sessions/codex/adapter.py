#!/usr/bin/env python3
"""Codex CLI's adapter: every function of ../adapter_lib.py's Harness.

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


HARNESS = lib.Harness(
    name=os.path.basename(here),
    label="Codex",
    data=rollout_io.data_folders(),
    find=lib.late(here, "find_session.py", "find"),
    extract=lib.late(here, "extract_session.py", "extract"),
    uses=lib.late(here, "uses.py", "uses"),
    waits=lib.late(here, "uses.py", "waits"),
    spend=lib.late(here, "spend.py", "spend"),
    skill_dirs=[os.path.expanduser("~/.agents/skills")],
)


if __name__ == "__main__":
    raise SystemExit(lib.main(HARNESS))
