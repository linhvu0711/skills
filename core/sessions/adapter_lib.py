"""The adapter contract every harness folder under sessions/ keeps.

A harness folder with an ``adapter.py`` is one harness audit-agent-setup can read. Its
adapter calls this module's ``main`` with the harness's own finder and
extractor, and gets the same two subcommands as every other adapter:

    adapter.py find    --root R... | --all-projects  [--since D] [--until D] [--query Q] [--id PREFIX]...
    adapter.py extract <id or path> [--summary] [--after-compact] [--max-result-chars N]

A harness that keeps none of its folders on this machine is not installed,
and its ``find`` prints []. ``find`` prints a JSON list of rows
{"harness", "id", "modified", "cwd", "title", "size", "path", "subagents",
"score", "current", "prompts", "first_prompt", "age", "active"}, plus
"unreadable" on a row the harness could not read. Dates are local YYYY-MM-DD
and count a session by its last activity. "score" is the finder's match score
for --query (0 with none), "current" is true for the session the command runs
in, "prompts" counts its prompts, "age" reads as "3h ago", and "active" is its
last activity in epoch seconds, for sorting. ``extract --summary`` renders
only the prompts and the replies; ``--after-compact`` starts at the last
compaction summary in a harness that has one, and a harness with none renders
the whole session. The finders keep their own flags and keys; this hides
those differences. find_all.py, next to
this file, runs every adapter's find in one call through ``find`` and
``installed``. ``load`` loads a sibling module by its path, and ``injected`` says whether
a user message is text that harness put there.
"""

from __future__ import annotations

import argparse
import codecs
import datetime as dt
import importlib.util
import json
import os
import subprocess
import sys
import time
from dataclasses import dataclass
from typing import Callable


class Harness:
    """One harness: its name and its name for people, the folders it keeps
    sessions in, its find(scope, query), its extractor script, and the extract
    flags its extractor takes, --max-result-chars among them. A harness with
    no find has a finder script instead, run with the flags it takes for
    (roots, or None for every project; days, or None for all time), the
    finder row's title, and the environment variable that holds the id of
    the session a command runs in."""

    def __init__(self, name: str, label: str, data: list, extractor: str, extract_flags: tuple[str, ...],
                 find: Callable[["Scope", str], list] | None = None, finder: str = "",
                 flags: Callable[[list | None, int | None], list] | None = None,
                 title: Callable[[dict], str] | None = None, current: str = ""):
        self.name, self.label, self.data, self.find = name, label, data, find
        self.finder, self.extractor, self.flags, self.title = finder, extractor, flags, title
        self.current, self.extract_flags = current, extract_flags


def first_day(days: int | None) -> dt.date | None:
    """The first day of the last N days, today counted as the first."""
    return dt.date.today() - dt.timedelta(days=days - 1) if days else None


@dataclass
class Scope:
    """Which sessions a find keeps: those whose cwd is a root, or below one
    with subdirs (roots None: every project), and whose last activity falls
    from since to until, in local days, both ends kept."""

    roots: tuple | None
    subdirs: bool = False
    since: dt.date | None = None
    until: dt.date | None = None

    def __post_init__(self):
        if self.roots is not None:
            self.roots = tuple(os.path.abspath(os.path.expanduser(r)) for r in self.roots)

    @classmethod
    def last_days(cls, roots, subdirs: bool, days: int | None) -> "Scope":
        return cls(roots, subdirs, first_day(days))

    def days(self) -> int | None:
        """The window as the day count a finder's flag takes."""
        return (dt.date.today() - self.since).days + 1 if self.since else None

    def in_roots(self, cwd) -> bool:
        if self.roots is None:
            return True
        if not cwd:
            return False
        c = os.path.normpath(os.path.expanduser(cwd))
        return any(c == r or (self.subdirs and c.startswith(r.rstrip(os.sep) + os.sep)) for r in self.roots)

    def in_window(self, when: float) -> bool:
        d = dt.date.fromtimestamp(when)
        return not (self.since and d < self.since) and not (self.until and d > self.until)


def scope_of(args) -> Scope:
    """A find's scope. Subfolders count, since every adapter asks its finder
    for them."""
    return Scope(None if args.all_projects else args.root, True, args.since, args.until)


def age(mtime: float) -> str:
    """The row's "age": how long ago mtime was, as "3h ago"."""
    mins = max(0.0, time.time() - mtime) / 60
    if mins < 60:
        return f"{int(mins)}m ago"
    if mins < 60 * 24:
        return f"{int(mins / 60)}h ago"
    days = mins / 60 / 24
    if days < 14:
        return f"{int(days)}d ago"
    return f"{int(days / 7)}w ago"


def session_row(harness: str, *, id, cwd, first_prompt, prompts, score, path, size, subagents,
                active: float, current: bool, title: str | None = None) -> dict:
    """One session's row in the shared shape. With no title of its own, a
    session is titled by its first prompt."""
    return {"harness": harness, "id": id, "modified": dt.date.fromtimestamp(active).isoformat(),
            "cwd": cwd, "title": title or first_prompt or "", "size": size,
            "path": path, "subagents": subagents or [],
            "score": score, "current": current,
            "prompts": prompts, "first_prompt": first_prompt,
            "age": age(active), "active": float(active)}


def unreadable_row(harness: str, path: str, active: float, why: str) -> dict:
    """The row of a session the harness could not read: its id and project
    are inside it, so only its path and last change are known."""
    return {"harness": harness, "id": None, "modified": dt.date.fromtimestamp(active).isoformat(),
            "cwd": None, "title": None, "size": None, "path": path, "subagents": [], "score": None,
            "current": False, "prompts": None, "first_prompt": None, "age": None, "active": float(active),
            "unreadable": f"{why}, project unknown"}


# By real path: adapters and finders load the same helpers, and find-all runs
# every finder in one process, so each file runs once.
_loaded: dict = {}


def load(name, path):
    """The module at path, under name. A file loaded before is not run again."""
    key = os.path.realpath(path)
    if key in _loaded:
        return _loaded[key]
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    # Registered before it runs: dataclasses looks a module up in sys.modules, and
    # Python 3.11 and older fail on a dataclass in it without this.
    sys.modules[name] = module
    spec.loader.exec_module(module)
    _loaded[key] = module
    return module


# What each harness puts at the start of a user message the user did not
# type, by harness name. One harness's marker can open a real prompt in
# another, so each reads only its own.
INJECTED = {
    # Claude Code's command output and shell wrappers.
    "claude": (
        "<local-command-caveat>",
        "<local-command-stdout>",
        "<command-stdout>",
        "<bash-stdout>",
        "<bash-input>",
    ),
    # Codex's instructions and context blocks.
    "codex": (
        "# AGENTS.md instructions",
        "AGENTS.md instructions for",
        "<INSTRUCTIONS>",
        "<environment_context>",
        "<user_instructions>",
        "# Collaboration Mode",
        "<user_shell_environment>",
        "<recommended_plugins>",
        "========= MEMORY_SUMMARY BEGINS =========",
    ),
}


def injected(text: str, harness: str) -> bool:
    """True when a user message is text this harness injected, not a prompt."""
    return text.lstrip().startswith(INJECTED[harness])


def _day(value: str) -> dt.date:
    try:
        return dt.date.fromisoformat(value)
    except ValueError:
        raise argparse.ArgumentTypeError(f"not a YYYY-MM-DD date: {value}")


def find_args(p: argparse.ArgumentParser) -> None:
    """The arguments of a find: where, when, and what."""
    where = p.add_mutually_exclusive_group(required=True)
    where.add_argument("--root", action="append", help="a project folder; repeat for several, subfolders count")
    where.add_argument("--all-projects", action="store_true")
    p.add_argument("--since", type=_day, help="first day of last activity, YYYY-MM-DD")
    p.add_argument("--until", type=_day, help="last day of last activity, YYYY-MM-DD")
    p.add_argument("--query", default="", help="keywords the finder scores")
    p.add_argument("--id", action="append", default=[], help="keep sessions whose id starts with this")


def _parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(description="One harness's sessions, in the shape every adapter shares.")
    sub = ap.add_subparsers(dest="cmd", required=True)
    find_args(sub.add_parser("find"))
    p = sub.add_parser("extract")
    p.add_argument("path", help="a session id or the path of its file")
    p.add_argument("--summary", action="store_true", help="only the prompts and the replies")
    p.add_argument("--after-compact", action="store_true",
                   help="start at the last compaction summary, where the harness has one")
    p.add_argument("--max-result-chars", type=int, default=300)
    return ap


class Failed(Exception):
    """A harness whose find failed."""


def installed(h: Harness) -> bool:
    """With none of its folders here the harness is not installed, and its finder is not run."""
    return any(os.path.isdir(d) for d in h.data)


def find(h: Harness, scope: Scope, query: str, ids: list[str]) -> list[dict]:
    """The rows of h's sessions in scope, scored against query, kept to the
    sessions whose id starts with one of ids when there are any."""
    if scope.since and scope.since > dt.date.today():
        return []
    if h.find:
        # One harness's error must not hide the other harnesses' rows.
        try:
            rows = h.find(scope, query)
        except Exception as e:
            raise Failed(f"{h.name} finder failed: {type(e).__name__}: {e}") from e
    else:
        rows = _finder_rows(h, scope, query)
    if not ids:
        return rows
    # An unreadable session's id is inside it; its file name holds the id.
    return [r for r in rows
            if any(str(r["id"]).startswith(i) if r["id"] is not None else i in os.path.basename(r["path"])
                   for i in ids)]


def _finder_rows(h: Harness, scope: Scope, query: str) -> list[dict]:
    cmd = [sys.executable, h.finder, query, *h.flags(None if scope.roots is None else list(scope.roots), scope.days())]
    if not query:
        cmd.append("--all")
    # Both ends pinned to UTF-8: an inherited PYTHONIOENCODING or locale would
    # make the finder write in one encoding and this side read in another.
    try:
        done = subprocess.run(cmd, capture_output=True, encoding="utf-8",
                              env={**os.environ, "PYTHONIOENCODING": "utf-8"})
    except UnicodeDecodeError:
        raise Failed(f"{h.name} finder failed: output is not UTF-8")
    try:
        out = json.loads(done.stdout)
    except ValueError:
        last = (done.stderr or done.stdout).strip().splitlines()[-1:] or ["no output"]
        raise Failed(f"{h.name} finder failed: {last[0]}")
    rows = []
    current = os.environ.get(h.current, "")
    for s in out.get("sessions", []):
        if not scope.in_window(float(s["modified"])):
            continue
        rows.append(session_row(h.name, id=s.get("id"), cwd=s.get("cwd"), title=h.title(s),
                                first_prompt=s.get("first_prompt"), prompts=s.get("n_prompts"),
                                score=s.get("score"), path=s.get("path"), size=s.get("size"),
                                subagents=s.get("subagents"), active=float(s["modified"]),
                                current=bool(current) and s.get("id") == current))
    # The finder already kept an unreadable session to the window's start.
    for u in out.get("unreadable", []):
        if scope.in_window(float(u["modified"])):
            rows.append(unreadable_row(h.name, u["path"], float(u["modified"]), u["why"]))
    return rows


def print_json(obj) -> None:
    # Raw text only when stdout is UTF-8: a Latin-1 PYTHONIOENCODING cannot
    # write an emoji, and JSON's \u escapes read the same under any encoding.
    utf8 = codecs.lookup(sys.stdout.encoding or "ascii").name == "utf-8"
    print(json.dumps(obj, indent=2, ensure_ascii=not utf8))


def main(h: Harness) -> int:
    args = _parser().parse_args()
    if args.cmd == "extract":
        # A flag this harness's extractor lacks is dropped, so one call fits every harness.
        asked = [f for f, on in (("--summary", args.summary), ("--after-compact", args.after_compact))
                 if on and f in h.extract_flags]
        if "--max-result-chars" in h.extract_flags:
            asked += ["--max-result-chars", str(args.max_result_chars)]
        return subprocess.run([sys.executable, h.extractor, args.path, *asked]).returncode
    try:
        rows = find(h, scope_of(args), args.query, args.id) if installed(h) else []
    except Failed as e:
        sys.exit(f"stop: {e}")
    print_json(rows)
    return 0
