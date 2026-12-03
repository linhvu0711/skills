"""Find Antigravity chats for ../adapter_lib.py.

find(scope, query) reads each chat in store.folders(), keeps the chats in the
scope by their last step, scores them against the query with ../rank.py, and
returns rows in the shared shape. A file that is not a chat is an unreadable
row.
"""

import os
import sys

here = os.path.dirname(os.path.abspath(__file__))
# `python3 -I` leaves the script's folder off sys.path, so the sessions folder goes on it here.
sys.path.insert(0, os.path.dirname(here))
import adapter_lib  # noqa: E402  # adapter_lib imports only after the sys.path line above

store = adapter_lib.load("store", os.path.join(here, "store.py"))
rank = adapter_lib.load("rank", os.path.join(here, "..", "rank.py"))

WEIGHTS = {"prompts": 2.0, "body": 1.0}
NAME = os.path.basename(here)


def find(scope, query):
    """The rows of the chats in scope, scored against query."""
    rows, docs, unreadable = [], [], []
    for folder in store.folders():
        try:
            names = sorted(n for n in os.listdir(folder) if n.endswith(".db"))
        except FileNotFoundError:
            continue
        for name in names:
            path = os.path.join(folder, name)
            try:
                chat = store.read(path)
            except store.Unreadable as e:
                mtime = os.path.getmtime(path)
                if scope.in_window(mtime):
                    unreadable.append(adapter_lib.unreadable_row(NAME, path, mtime, str(e)))
                continue
            if chat is None or not scope.in_window(chat.last) or not scope.in_roots(chat.cwd):
                continue
            prompts = [t for role, t in chat.turns if role == "user"]
            replies = [t for role, t in chat.turns if role == "assistant"]
            rows.append({"id": chat.id, "cwd": chat.cwd, "title": chat.title,
                         "first_prompt": prompts[0] if prompts else "", "n_prompts": len(prompts),
                         "path": chat.path, "size": chat.size, "modified": chat.last, "notes": chat.notes})
            docs.append({"prompts": "\n".join(prompts), "body": "\n".join(replies)})

    kept, _ = rank.pick(rows, docs, query, WEIGHTS)
    # agy sets no environment variable with the chat's id, so no row is this session.
    return [adapter_lib.session_row(NAME, id=r["id"], cwd=r["cwd"], title=r["title"],
                                    first_prompt=r["first_prompt"], prompts=r["n_prompts"], score=r["score"],
                                    path=r["path"], size=r["size"], subagents=[], active=r["modified"],
                                    current=False, notes=r["notes"])
            for r in kept] + unreadable
