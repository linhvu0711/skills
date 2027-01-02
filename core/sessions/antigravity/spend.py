"""What one Antigravity chat spent, per ../adapter_lib.py's Spend.

store.py reads the requests. The chat holds no sign of a skill it ran, so a
skill starts when the chat opens its SKILL.md.
"""

import os
import re

import adapter_lib as lib

here = os.path.dirname(os.path.abspath(__file__))
store = lib.load("store", os.path.join(here, "store.py"))

EFFORT = re.compile(r"\(([^()]*)\)\s*$")


def _effort(name: str) -> str:
    """The effort in a model's name: the last word in its brackets, as in `Gemini Neon (Medium)`."""
    found = EFFORT.search(name)
    return found[1].split()[-1].lower() if found and found[1].split() else ""


def spend(path: str) -> lib.Spend:
    chat = store.read(path)
    replies, calls = store.requests(path)
    ids = {r.name: r.model for r in replies if r.model}
    requests = [lib.Request(r.id, r.at, r.model or ids.get(r.name, r.name), _effort(r.name), r.fresh, r.write, 0, r.read, r.output)
                for r in replies]
    opened = [(before, call.args["Path"]) for before, call, _ in calls if call.name == "read_file" and call.args.get("Path")]
    counted = any(r.held or r.output for r in requests)
    replied = bool(chat) and any(role == "assistant" for role, _ in chat.turns)
    return lib.Spend(
        requests=requests,
        outputs=[lib.Output(before, call.name, call.args.get("CommandLine") or "", size) for before, call, size in calls],
        skills=[(before, os.path.basename(os.path.dirname(file))) for before, file in opened if os.path.basename(file) == "SKILL.md"],
        helper="",
        in_t3=os.path.abspath(path).startswith(store.roots()[1] + os.sep),
        notes=[lib.NO_COUNTS] if replied and not counted else [])
