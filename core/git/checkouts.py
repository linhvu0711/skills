"""Which repo a folder on disk belongs to, for the scripts that read past
sessions: a session can have run in the main checkout, in a worktree, or in a
worktree that is gone since. checkout.sh, next to this file, lists them all.
"""

from __future__ import annotations

import os
import subprocess

CHECKOUT = os.path.join(os.path.dirname(os.path.realpath(__file__)), "checkout.sh")


def _checkout(*args: str) -> str | None:
    """checkout.sh's output, or None when it stops, as on a repo with no GitHub origin."""
    done = subprocess.run(["bash", CHECKOUT, *args], capture_output=True, text=True)
    return done.stdout if done.returncode == 0 else None


class Checkout:
    """The repo of one folder: root is that folder, and main the repo's main
    checkout, or None when the folder is in no repo."""

    def __init__(self, folder: str):
        self.root = os.path.realpath(folder)
        listed = _checkout("worktrees", self.root) or ""
        self.trees = [os.path.realpath(line.split("WORKTREE=", 1)[1]) for line in listed.splitlines() if "WORKTREE=" in line]
        self.held = [os.path.realpath(f) for f in (_checkout("folders", self.root) or "").splitlines()]
        # git lists the main checkout first.
        self.main = self.trees[0] if self.trees else None

    def place(self, path: str) -> str | None:
        """The path from the repo root of a folder or file at path, in the
        repo or one of its worktrees, or None when it is in none of them."""
        real = os.path.realpath(os.path.expanduser(path))
        for top in [self.root, *self.trees]:
            if real == top:
                return ""
            if real.startswith(top + os.sep):
                return real[len(top) + 1:]
        for held in self.held:
            if real.startswith(held + os.sep):
                branch, _, rest = real[len(held) + 1:].partition(os.sep)
                return rest if branch else None
        return None
