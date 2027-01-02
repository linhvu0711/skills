"""Where each request of a session belongs: its project, its skill, and its helper."""

from __future__ import annotations

import bisect
import os
import re
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
CORE = os.path.join(HERE, "..", "..", "..", "core")
sys.path[:0] = [os.path.join(CORE, "git"), os.path.join(CORE, "sessions")]
import adapter_lib as lib  # noqa: E402  # adapter_lib imports only after the sys.path line above
from checkouts import Checkout  # noqa: E402  # as above
from read_logs import Log  # noqa: E402  # as above

NO_SKILL = "no skill"
# A helper started through T3 is a chat of its own, and T3 writes lines of its own above this one.
AGENT = re.compile(r"^Agent: ([\w-]+)$", re.M)


def folder_names(folder: str) -> set[str]:
    try:
        return set(os.listdir(folder))
    except OSError:
        return set()


class Chats:
    """The sessions of a find, to ask where a request of one of their logs belongs."""

    def __init__(self, sessions: list[dict], logs: list[Log], harnesses: list[lib.Harness]):
        self.sessions = {row["path"]: row for row in sessions}
        self.spends = {log.path: log.value for log in logs if not log.why}
        self.everywhere = {name for h in harnesses for folder in h.skill_dirs for name in folder_names(folder)}
        self.mains = self._mains({row["cwd"] or "" for row in sessions})
        self.skills = {main: self.everywhere.union(*(folder_names(os.path.join(main, d, "skills")) for d in (".claude", ".agents") if main))
                       for main in self.mains.values()}

    @staticmethod
    def _mains(folders: set[str]) -> dict[str, str]:
        """The main checkout of each folder, a gone worktree's too, or the folder itself when it is in no known repo."""
        checkouts = {folder: Checkout(folder) for folder in folders if os.path.isdir(folder)}
        known = [c for c in checkouts.values() if c.main]
        out = {"": ""}  # a chat that names no folder is in no repo
        for folder in folders - {""}:
            mine = [checkouts[folder]] if folder in checkouts else [c for c in known if c.place(folder) is not None]
            out[folder] = next((c.main for c in mine if c.main), folder)
        return out

    def _main(self, log: Log) -> str:
        return self.mains[self.sessions[log.session]["cwd"] or ""]

    def project(self, log: Log) -> str:
        """The name of the folder the chat's project is in."""
        return os.path.basename(self._main(log)) or "no project"

    def skill(self, log: Log, index: int) -> str:
        """The skill a request ran under. A helper's requests all take the one
        its parent was in when the helper started."""
        path = log.path
        if log.path != log.session and log.session in self.spends:
            path, started = log.session, log.value.requests[0].at
            index = bisect.bisect_right([r.at for r in self.spends[path].requests], started) - 1
        names = self.skills[self._main(log)]
        return next((name for start, name in reversed(self.spends[path].skills) if start <= index and name in names), NO_SKILL)

    def helper(self, log: Log) -> str:
        """The helper whose log it is, or empty for a chat's own log."""
        if log.path != log.session or log.value.helper:
            return log.value.helper
        agent = AGENT.search(self.sessions[log.session]["first_prompt"] or "")
        return agent[1] if agent else ""
