#!/usr/bin/env python3
"""Antigravity's adapter: every function of ../adapter_lib.py's Harness.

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


def _shell(call, chat):
    """The (command, folder) of a step that ran a shell command, or None."""
    if call.name != "run_command" or not call.args.get("CommandLine"):
        return None
    return call.args["CommandLine"], call.folder or chat.cwd


def uses(path):
    """The files a chat read and the commands it ran, from its type 132 steps."""
    out = lib.Uses([], [], set())
    chat = store.read(path)
    for call in chat.calls if chat else []:
        if call.name == "read_file" and call.args.get("Path"):
            out.reads.append(call.args["Path"])
        elif ran := _shell(call, chat):
            out.commands.append(ran)
    return out


def waits(path):
    """The wait of each tool call of a chat that has its times."""
    chat = store.read(path)
    out = []
    for call in chat.calls if chat else []:
        if call.start and call.end:
            out.append(lib.Wait(call.name, *(_shell(call, chat) or ("", "")), [(call.start, call.end)], call.error))
    return out


HARNESS = lib.Harness(
    name=os.path.basename(here),
    label="Antigravity",
    # No listing here: find-all loads every adapter before any find, so a
    # folder that cannot be listed must fail in find, as this harness's error.
    data=store.roots(),
    find=lib.late(here, "find_session.py", "find"),
    extract=lib.late(here, "extract_session.py", "extract"),
    uses=uses,
    waits=waits,
    spend=lib.late(here, "spend.py", "spend"),
    skill_dirs=[os.path.expanduser("~/.gemini/config/skills")],
)


if __name__ == "__main__":
    raise SystemExit(lib.main(HARNESS))
