"""Find Codex sessions for ../adapter_lib.py.

Codex stores every session as a rollout at
    ~/.codex/sessions/YYYY/MM/DD/rollout-<stamp>-<id>.jsonl
and moves an archived one, under the same name, to
    ~/.codex/archived_sessions/rollout-<stamp>-<id>.jsonl
Both folders come from rollout_io.data_folders(). Each rollout (older ones
compressed as .jsonl.zst) starts with a ``session_meta`` record carrying the
session id, cwd, and start time. The user's own prompts and the assistant's replies follow as
``response_item`` records.

find(scope, query) reads those rollouts, leaves out helper threads and
headless `codex exec` runs, keeps the sessions in the scope by the rollout's
mtime, scores them against the query with ../rank.py, and returns rows in the
shared shape.

Speed: a rollout never changes once its day is over, so parsed content is kept
in an index (``~/.cache/skills-sessions/codex-index.json``, or
``/tmp/skills-sessions/`` when the home cache is read-only) keyed by path, size,
and mtime. The first run over a new project parses that project's rollouts
once; later runs only parse files that are new or still growing. The cwd of
every rollout is read from line 1, so rollouts of other projects cost one
line each, never a full parse.

Read-only: never modifies any rollout. A rollout this machine cannot read, as
one it may not open, or a compressed one with no Python 3.14+ and no zstd, is
an unreadable row.
"""

from __future__ import annotations

import datetime as dt
import json
import os
import sys
import tempfile

here = os.path.dirname(os.path.abspath(__file__))
# `python3 -I` leaves the script's folder off sys.path, so the sessions folder goes on it here.
sys.path.insert(0, os.path.dirname(here))
import adapter_lib  # noqa: E402  # adapter_lib imports only after the sys.path line above

rollout_io = adapter_lib.load("rollout_io", os.path.join(here, "rollout_io.py"))
rank = adapter_lib.load("rank", os.path.join(here, "..", "rank.py"))
chat_log = adapter_lib.load("chat_log", os.path.join(here, "..", "chat_log.py"))
markers = adapter_lib.load("codex_markers", os.path.join(here, "markers.py"))

INDEX_PATHS = (
    os.path.join(os.path.expanduser("~"), ".cache", "skills-sessions", "codex-index.json"),
    os.path.join("/tmp", "skills-sessions", "codex-index.json"),  # Codex sandbox fallback
)
INDEX_VERSION = 9  # 9: an entry keeps its count of lines that are not JSON; 8: prompts skip Codex's injected text, and an entry keeps its ctime; 7: prompts skip injected text by prefix; 6: body keeps 50k chars; 5: meta keeps the parent of a helper thread; 4: the source; 3: prompts is a list

PROMPTS_CAP = 20_000       # chars of user prompts kept per session for scoring
BODY_CAP = 50_000          # chars of assistant text kept per session: a chat another skill started holds its topic here

BLOB_LEN = 20_000

# A word the user typed says what they steered toward; the agent's replies
# still count, since a chat another skill started holds its topic only there.
WEIGHTS = {"prompts": 2.0, "body": 1.0}
NAME = os.path.basename(here)



def is_blob(text: str) -> bool:
    return len(text) > BLOB_LEN or adapter_lib.injected(text, markers.INJECTED)


def read_meta(path: str) -> dict | None:
    """Line 1 only: id, cwd, timestamp. Cheap enough to run over every rollout.
    None for a first line still being written; ValueError for a whole first
    line that is not JSON."""
    with rollout_io.open_rollout(path) as h:
        first = h.readline()
    try:
        o = json.loads(first)
    except ValueError:
        if not first.endswith("\n"):
            return None
        raise ValueError("first line is not JSON")
    if o.get("type") != "session_meta":
        return None
    p = o.get("payload") or {}
    source = p.get("source")
    subagent = bool(p.get("parent_thread_id")) or (isinstance(source, dict) and "subagent" in source)
    parent = p.get("parent_thread_id")
    if not parent and isinstance(source, dict):
        sub = source.get("subagent")
        # Older rollouts name the helper kind as a plain string here, with no parent.
        spawn = (sub.get("thread_spawn") or {}) if isinstance(sub, dict) else {}
        parent = spawn.get("parent_thread_id")
    return {"id": p.get("id"), "cwd": p.get("cwd"), "timestamp": p.get("timestamp"),
            "subagent": subagent, "parent": parent,
            "source": source if isinstance(source, str) else None}


def parse_content(path: str) -> dict:
    """Full parse: user prompts and assistant text."""
    first = None
    n_user = 0
    prompts, plen = [], 0
    body, blen = [], 0
    with rollout_io.open_rollout(path) as h:
        log = chat_log.Rows(h)
        for o in log:
            if o.get("type") != "response_item":
                continue
            item = o.get("payload") or {}
            kind = item.get("type")
            if kind == "message":
                role = item.get("role")
                text = chat_log.text_of(item.get("content")).strip()
                if not text:
                    continue
                if role == "user":
                    if is_blob(text):
                        continue
                    n_user += 1
                    if first is None:
                        first = text
                    if plen < PROMPTS_CAP:
                        prompts.append(text)
                        plen += len(text)
                elif role == "assistant" and blen < BODY_CAP:
                    body.append(text)
                    blen += len(text)
            elif kind == "agent_message" and blen < BODY_CAP:
                text = chat_log.text_of(item.get("content")) or str(item.get("message") or "")
                if text.strip():
                    body.append(text)
                    blen += len(text)

    return {
        "first_prompt": rank.cap(first),
        "n_prompts": n_user,
        "prompts": prompts,
        "body": "\n".join(body),
        "bad_lines": log.bad,
    }



def load_index() -> dict:
    for path in INDEX_PATHS:
        try:
            with open(path, encoding="utf-8") as h:
                idx = json.load(h)
            if idx.get("version") == INDEX_VERSION:
                return idx
        except (OSError, ValueError):
            continue
    return {"version": INDEX_VERSION, "files": {}}


def save_index(idx: dict) -> None:
    """Try each index location in order; the first writable one wins."""
    last = None
    for path in INDEX_PATHS:
        try:
            os.makedirs(os.path.dirname(path), exist_ok=True)
            # A name of its own, so a search that runs at the same time keeps its file.
            fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=os.path.basename(path) + ".")
            try:
                with os.fdopen(fd, "w", encoding="utf-8") as h:
                    json.dump(idx, h, ensure_ascii=False)
                os.replace(tmp, path)
            finally:
                if os.path.exists(tmp):
                    os.remove(tmp)
            return
        except OSError as e:
            last = e
    print(f"warning: could not save index: {last}", file=sys.stderr)


def rollout_paths():
    """Every rollout in Codex's data folders."""
    for root in rollout_io.data_folders():
        for dp, _, names in os.walk(root):
            for name in names:
                if rollout_io.is_rollout_name(name):
                    yield os.path.join(dp, name)


def start_day(path: str) -> dt.date | None:
    """The day a rollout started: its YYYY/MM/DD folder, or in the flat
    archive the rollout-YYYY-MM-DD stamp of its name."""
    try:
        y, m, d = os.path.normpath(path).split(os.sep)[-4:-1]
        return dt.date(int(y), int(m), int(d))
    except (ValueError, TypeError):
        pass
    try:
        return dt.date.fromisoformat(os.path.basename(path)[len("rollout-"):len("rollout-YYYY-MM-DD")])
    except ValueError:
        return None


def collect(paths, scope, idx: dict) -> tuple[list[dict], list[dict]]:
    """Return the sessions in scope, parsing only what the index lacks, and
    the unreadable rows of the rollouts in the window it could not read.

    Subagent threads (spawned by another session) are skipped: the user never
    typed into them, so they only add noise. Headless `codex exec` runs are
    skipped too. Every path still feeds the helper map, since a helper can sit
    in another day folder than its parent or be older than a resumed parent.
    Each session row lists the rollouts of its helper threads, and of their
    helpers, in "subagents"."""
    files = idx["files"]
    unreadable = []

    def unread(key, st, why):
        if scope.in_window(st.st_mtime):
            unreadable.append(adapter_lib.unreadable_row(NAME, key, st.st_mtime, why))

    out = []
    helpers = {}
    dirty = False
    for p in paths:
        key = str(p)
        try:
            st = os.stat(p)
        except FileNotFoundError:
            continue
        ent = files.get(key)
        # ctime too: a chmod changes only it, and a file that lost read permission must be read again.
        fresh = ent and ent["size"] == st.st_size and ent["mtime"] == st.st_mtime and ent.get("ctime") == st.st_ctime
        if not fresh:
            try:
                meta = read_meta(p)
            except OSError as e:
                # Its cwd is inside the file, so only the window can filter it.
                unread(key, st, e.strerror or str(e))
                continue
            except ValueError as e:
                unread(key, st, str(e))
                continue
            if not meta:
                continue
            ent = {"size": st.st_size, "mtime": st.st_mtime, "ctime": st.st_ctime, **meta}
            files[key] = ent
            dirty = True
        if ent.get("parent"):
            helpers.setdefault(ent["parent"], []).append(key)
        if not scope.in_window(st.st_mtime):
            continue
        if not scope.in_roots(ent.get("cwd")):
            continue
        if ent.get("subagent"):
            continue
        if ent.get("source") == "exec":
            continue
        if "prompts" not in ent:
            try:
                ent.update(parse_content(p))
            except OSError as e:
                # Not cached, so the next run reads it again.
                unread(key, st, e.strerror or str(e))
                continue
            dirty = True
        out.append({"path": key, "modified": st.st_mtime, "size": st.st_size, **ent})
    if dirty:
        save_index(idx)
    for s in out:
        s["subagents"] = helper_paths(s.get("id"), helpers, files)
    return out, unreadable


def helper_paths(sid, helpers: dict, files: dict) -> list[str]:
    """Every rollout spawned under sid, a helper's own helpers included."""
    seen, todo, found = {sid}, [sid], []
    while todo:
        for key in helpers.get(todo.pop(), []):
            found.append(key)
            hid = files.get(key, {}).get("id")
            if hid and hid not in seen:
                seen.add(hid)
                todo.append(hid)
    return sorted(found)



def find(scope, query):
    """The rows of the sessions in scope, scored against query. A resumed
    rollout stays in its start-day folder, so the window goes by the file's
    mtime instead of the folder."""
    idx = load_index()
    # Helpers can sit outside the window (filed under a later day, or older than
    # a resumed parent), but a helper never starts before its parent. So read
    # every folder from the earliest day a picked session started; with no
    # window start, that is every folder.
    paths = list(rollout_paths())
    if scope.since is not None:
        picked = []
        for p in paths:
            try:
                st = os.stat(p)
            except FileNotFoundError:
                continue
            if scope.in_window(st.st_mtime):
                picked.append(start_day(p))
        first = min((d for d in picked if d), default=None)
        paths = [p for p in paths if first and (start_day(p) or first) >= first]

    sessions, unreadable = collect(paths, scope, idx)
    docs = [{"prompts": "\n".join(s["prompts"]), "body": s["body"]} for s in sessions]
    ranked, _ = rank.pick(sessions, docs, query, WEIGHTS)
    current = os.environ.get("CODEX_THREAD_ID", "")
    return [adapter_lib.session_row(NAME, id=s.get("id"), cwd=s.get("cwd"), first_prompt=s.get("first_prompt"),
                                    prompts=s.get("n_prompts"), score=s.get("score"), path=s["path"],
                                    size=s["size"], subagents=s["subagents"], active=s["modified"],
                                    current=bool(current) and s.get("id") == current,
                                    notes=chat_log.skipped_note(s["bad_lines"]))
            for s in ranked] + unreadable
