"""The adapter contract every harness folder under sessions/ keeps.

A harness folder with an ``adapter.py`` is one harness audit-agent-sessions can read. Its
adapter calls this module's ``main`` with its Harness, whose ``find(scope, query)``
and ``extract(path, options)`` both run in this process, and gets the same two
subcommands as every other adapter. ``find`` returns rows in the shared shape
that ``find_rows`` and ``unreadable_row`` build. ``extract`` returns the
transcript as text and takes an ``ExtractOptions``; a harness leaves out the
options its log has no use for:

    adapter.py find    --root R... | --all-projects  [--since D] [--until D] [--query Q] [--id PREFIX]...
    adapter.py extract <id or path> [--summary] [--after-compact] [--max-result-chars N]

A harness that keeps none of its folders on this machine is not installed,
and its ``find`` prints []. ``find`` prints a JSON list of rows
{"harness", "id", "modified", "cwd", "title", "size", "path", "subagents",
"score", "current", "prompts", "first_prompt", "age", "active", "notes"}, plus
"unreadable" on a row the harness could not read. "notes" lists what could not
be read in a session, such as "1 line skipped: not JSON". Dates are local YYYY-MM-DD
and count a session by its last activity. "score" is the finder's match score
for --query (0 with none), "current" is true for the session the command runs
in, "prompts" counts its prompts, "age" reads as "3h ago", and "active" is its
last activity in epoch seconds, for sorting. ``extract --summary`` renders
only the prompts and the replies; ``--after-compact`` starts at the last
compaction summary in a harness that has one, and a harness with none renders
the whole session. ``uses(path)`` gives the ``Uses`` of one session log: the
files it read, the shell commands it ran, and the skills it ran. ``waits(path)``
gives the ``Wait`` of each tool call of one session log: how long the agent
waited for it, and the command when it ran one. ``spend(path)`` gives the
``Spend`` of one session log: the tokens of each model request. find_all.py, next
to this file, runs every adapter's find in one call through ``find`` and
``installed``, and read_logs.py reads many logs at once.
skills/audit-agent-files/scripts/read_count.py counts every adapter's uses,
skills/audit-agent-speed/scripts/waits.py adds up the waits, and
skills/cut-agent-cost/scripts/spend.py prices the requests. ``load`` loads a sibling module by its path, ``late`` waits
with that until the first call, and ``injected`` says whether a user message
starts with one of a harness's markers.
"""

from __future__ import annotations

import argparse
import codecs
import datetime as dt
import importlib.util
import json
import os
import sys
import time
from dataclasses import dataclass
from typing import Callable


@dataclass
class Uses:
    """What one session log shows it used: the absolute paths a read tool
    opened, each shell command with the folder it ran in, and the skills the
    harness's own run sign names."""

    reads: list[str]
    commands: list[tuple[str, str]]
    skills: set[str]


@dataclass
class Wait:
    """How long an agent waited for one tool call: the tool, the shell command
    with the folder it ran in (both empty for any other tool), and each span
    of waiting, as start and end in epoch seconds. A harness that looks again
    at a command still running gives one span per look. error is the text of a
    failed result, or empty."""

    tool: str
    command: str
    folder: str
    spans: list[tuple[float, float]]
    error: str = ""

    @property
    def seconds(self) -> float:
        return sum(end - start for start, end in self.spans)


@dataclass
class Request:
    """One request to the model: its id, which a copy in another log keeps, when
    it ran in epoch seconds, the model and its effort, and its tokens: fresh is
    input paid in full, write and write_1h went in the cache for 5 minutes and
    for an hour, read came from the cache."""

    id: str
    at: float
    model: str
    effort: str
    fresh: int
    write: int
    write_1h: int
    read: int
    output: int

    @property
    def held(self) -> int:
        """The tokens the chat held when it sent this request."""
        return self.fresh + self.write + self.write_1h + self.read


@dataclass
class Output:
    """What one tool call gave back: the index of the first request that
    carries it, the tool, its shell command or empty, and its characters."""

    before: int
    tool: str
    command: str
    chars: int


@dataclass
class Spend:
    """What one session log shows it spent: its requests in time order, the
    output of each tool call, each skill it started with the index of the next
    request, the helper's name when the log is a helper agent's, whether it ran
    in T3 Code, and notes on what could not be counted."""

    requests: list[Request]
    outputs: list[Output]
    skills: list[tuple[int, str]]
    helper: str
    in_t3: bool
    notes: list[str]


NO_COUNTS = "no token counts"  # the note of a log whose model replied and no request has any


@dataclass(frozen=True)
class ExtractOptions:
    """What an extract prints: only the prompts and the replies (summary),
    from the last compaction summary on (after_compact), and how many
    characters of each tool result."""

    summary: bool
    after_compact: bool
    max_result_chars: int


class Harness:
    """One harness: its name and its name for people, the folders it keeps
    sessions in, its find(scope, query), its extract(path, options), the
    transcript of one session, its uses(path), the Uses of one session log,
    its waits(path), the Wait of each tool call in one, its spend(path), the
    Spend of one, and the folders it loads skills from in every project."""

    def __init__(self, name: str, label: str, data: list, find: Callable[["Scope", str], list[dict]],
                 extract: Callable[[str, ExtractOptions], str], uses: Callable[[str], Uses],
                 waits: Callable[[str], list[Wait]], spend: Callable[[str], Spend], skill_dirs: list[str]):
        self.name, self.label, self.data, self.find = name, label, data, find
        self.extract, self.uses, self.waits, self.spend = extract, uses, waits, spend
        self.skill_dirs = skill_dirs


@dataclass
class Scope:
    """Which sessions a find keeps: those whose cwd is a root or below one
    (roots None: every project), and whose last activity falls from since to
    until, in local days, both ends kept. headless keeps also the runs nobody
    typed in: headless runs, and helpers whose parent is not in the answer."""

    roots: tuple | None
    since: dt.date | None = None
    until: dt.date | None = None
    headless: bool = False

    def __post_init__(self):
        if self.roots is not None:
            self.roots = tuple(os.path.abspath(os.path.expanduser(r)) for r in self.roots)

    def in_roots(self, cwd) -> bool:
        if self.roots is None:
            return True
        if not cwd:
            return False
        c = os.path.normpath(os.path.expanduser(cwd))
        return any(c == r or c.startswith(r.rstrip(os.sep) + os.sep) for r in self.roots)

    def in_window(self, when: float) -> bool:
        d = dt.date.fromtimestamp(when)
        return not (self.since and d < self.since) and not (self.until and d > self.until)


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


def session_row(harness: str, s: dict, current: str) -> dict:
    """The row of a session in the shared shape, from a finder's dict: "id",
    "cwd", "first_prompt", "n_prompts", "score", "path", "size", "modified" in
    epoch seconds, "notes", and, in a harness that has them, "title" and
    "subagents". With no title of its own, a session is titled by its first
    prompt. current is the id of the session the command runs in, or ""."""
    active = s["modified"]
    return {"harness": harness, "id": s["id"], "modified": dt.date.fromtimestamp(active).isoformat(),
            "cwd": s["cwd"], "title": s.get("title") or s["first_prompt"] or "", "size": s["size"],
            "path": s["path"], "subagents": s.get("subagents", []),
            "score": s["score"], "current": bool(current) and s["id"] == current,
            "prompts": s["n_prompts"], "first_prompt": s["first_prompt"],
            "age": age(active), "active": float(active), "notes": s["notes"]}


def unreadable_row(harness: str, path: str, active: float, why: str) -> dict:
    """The row of a session the harness could not read: its id and project
    are inside it, so only its path and last change are known."""
    return {"harness": harness, "id": None, "modified": dt.date.fromtimestamp(active).isoformat(),
            "cwd": None, "title": None, "size": None, "path": path, "subagents": [], "score": None,
            "current": False, "prompts": None, "first_prompt": None, "age": None, "active": float(active),
            "unreadable": f"{why}, project unknown", "notes": []}


def find_rows(harness: str, sessions: list[dict], docs: list[dict[str, str]], query: str,
              weights: dict[str, float], unreadable: list[dict], current: str = "") -> list[dict]:
    """A find's rows: the sessions rank.pick keeps for query, in its order,
    then the unreadable rows. docs[i] is the text of sessions[i]."""
    rank = load("rank", os.path.join(os.path.dirname(os.path.abspath(__file__)), "rank.py"))
    return [session_row(harness, s, current) for s in rank.pick(sessions, docs, query, weights)] + unreadable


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


def late(folder: str, file: str, name: str) -> Callable:
    """The function name of file in a harness's folder, loaded at its first
    call: a file that fails to load is then the error of the one command that
    needs it, and every other harness and command still runs."""
    def call(*args):
        module = load(f"{os.path.basename(folder)}_{file.removesuffix('.py')}", os.path.join(folder, file))
        return getattr(module, name)(*args)
    return call


def injected(text: str, markers: tuple[str, ...]) -> bool:
    """True when a user message starts with one of a harness's markers: text
    the harness put there, not a prompt."""
    return text.lstrip().startswith(markers)


def _day(value: str) -> dt.date:
    try:
        return dt.date.fromisoformat(value)
    except ValueError:
        raise argparse.ArgumentTypeError(f"not a YYYY-MM-DD date: {value}")


def epoch(stamp: str) -> float:
    """A log line's ISO time in epoch seconds."""
    return dt.datetime.fromisoformat(stamp.replace("Z", "+00:00")).timestamp()


def scope_args(p: argparse.ArgumentParser) -> None:
    """The arguments of a Scope: where and when. --all-projects leaves `root`
    None, which is every project."""
    where = p.add_mutually_exclusive_group(required=True)
    where.add_argument("--root", action="append", help="a project folder; repeat for several, subfolders count")
    where.add_argument("--all-projects", action="store_true")
    p.add_argument("--since", type=_day, help="first day of last activity, YYYY-MM-DD")
    p.add_argument("--until", type=_day, help="last day of last activity, YYYY-MM-DD")


def find_args(p: argparse.ArgumentParser) -> None:
    """The arguments of a find: its scope, and what it looks for."""
    scope_args(p)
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
    # One harness's error must not hide the other harnesses' rows.
    try:
        rows = h.find(scope, query)
    except Exception as e:
        raise Failed(f"{h.name} finder failed: {type(e).__name__}: {e}") from e
    if not ids:
        return rows
    # An unreadable session's id is inside it; its file name holds the id.
    return [r for r in rows
            if any(str(r["id"]).startswith(i) if r["id"] is not None else i in os.path.basename(r["path"])
                   for i in ids)]


def print_json(obj) -> None:
    # Raw text only when stdout is UTF-8: a Latin-1 PYTHONIOENCODING cannot
    # write an emoji, and JSON's \u escapes read the same under any encoding.
    utf8 = codecs.lookup(sys.stdout.encoding or "ascii").name == "utf-8"
    print(json.dumps(obj, indent=2, ensure_ascii=not utf8))


def main(h: Harness) -> int:
    args = _parser().parse_args()
    if args.cmd == "extract":
        print(h.extract(args.path, ExtractOptions(args.summary, args.after_compact, args.max_result_chars)))
        return 0
    try:
        rows = find(h, Scope(args.root, args.since, args.until), args.query, args.id) if installed(h) else []
    except Failed as e:
        sys.exit(f"stop: {e}")
    print_json(rows)
    return 0
