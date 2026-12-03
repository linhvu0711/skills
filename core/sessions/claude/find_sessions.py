"""Find Claude Code sessions for ../adapter_lib.py.

Claude Code stores every conversation as a JSONL transcript at
    ~/.claude/projects/<encoded-cwd>/<session-id>.jsonl
where <encoded-cwd> is the absolute working directory with every
non-alphanumeric character replaced by '-'.

find(scope, query) reads those transcripts, keeps the sessions in the scope,
scores them against the query with ../rank.py, and returns rows in the shared
shape. Read-only: never modifies any .jsonl. A transcript it cannot open is an
unreadable row.
"""
import glob
import os
import re
import sys

here = os.path.dirname(os.path.abspath(__file__))
# `python3 -I` leaves the script's folder off sys.path, so the sessions folder goes on it here.
sys.path.insert(0, os.path.dirname(here))
import adapter_lib  # noqa: E402  # adapter_lib imports only after the sys.path line above

rank = adapter_lib.load("rank", os.path.join(here, "..", "rank.py"))
chat_log = adapter_lib.load("chat_log", os.path.join(here, "..", "chat_log.py"))
markers = adapter_lib.load("claude_markers", os.path.join(here, "markers.py"))

COMMAND_TAGS = (
    "<command-name>",
    "<command-message>",
    "<command-args>",
    "<task-notification>",  # harness re-invocation when background work finishes — not a human prompt
)
BODY_CAP = 200_000  # cap chars indexed per session for scoring (keeps big files fast)
# A word in the title or a prompt says what the user steered toward; the
# agent's replies still count, since a chat another skill started (a lone
# "/ship 237") holds its topic only there.
WEIGHTS = {"title": 3.0, "prompts": 2.0, "body": 1.0}
NAME = os.path.basename(here)


def encode_cwd(path):
    """Mirror Claude Code's project-dir encoding: every non-alphanumeric -> '-'."""
    return re.sub(r"[^a-zA-Z0-9]", "-", path)


def session_dirs(project_dirs, include_subdirs, all_projects):
    """The project folders to read. With include_subdirs, also every folder whose
    encoded name extends a root's, such as <root>/.claude/worktrees/<name>; the
    encoding is lossy, so each session's real cwd is checked after."""
    root = os.path.join(os.path.expanduser("~"), ".claude", "projects")
    if not os.path.isdir(root):
        return []
    names = sorted(n for n in os.listdir(root) if os.path.isdir(os.path.join(root, n)))
    if all_projects:
        return [os.path.join(root, n) for n in names]
    out = []
    for d in project_dirs:
        enc = encode_cwd(os.path.abspath(d))
        for n in names:
            if n == enc or (include_subdirs and n.startswith(enc + "-")):
                path = os.path.join(root, n)
                if path not in out:
                    out.append(path)
    return out


def folder_is_root(sess, roots):
    """A transcript with no cwd counts when its folder is a root's own folder.
    With a cwd, the cwd decides, since two paths can share a folder name
    (/p/a-b and /p/a/b)."""
    return os.path.basename(os.path.dirname(sess["path"])) in {encode_cwd(r) for r in roots}


def strip_wrappers(text):
    """Drop slash-command/caveat/system-reminder scaffolding, return real text or ''."""
    if not text:
        return ""
    stripped = text.strip()
    # Command, caveat, or reminder markup is not a human prompt, but a slash command is kept.
    if stripped.startswith(COMMAND_TAGS) or adapter_lib.injected(stripped, markers.INJECTED):
        m = re.search(r"<command-name>([^<]+)</command-name>", text)
        if not m:
            return ""
        a = re.search(r"<command-args>([^<]*)</command-args>", text)
        return f"{m.group(1).strip()} {a.group(1).strip() if a else ''}".strip()
    if stripped.startswith("<system-reminder>") and stripped.endswith("</system-reminder>"):
        return ""
    cleaned = re.sub(r"<system-reminder>.*?</system-reminder>", " ", text, flags=re.S)
    cleaned = re.sub(r"<local-command-caveat>.*?</local-command-caveat>", " ", cleaned, flags=re.S)
    return cleaned.strip()


def is_bare_command(text):
    """True for a prompt that is just a slash-command token like '/clear' (no real prose)."""
    return bool(re.fullmatch(r"/[\w:-]+", text.strip()))


def parse_session(path):
    """Return a dict of metadata for one .jsonl transcript."""
    sid = os.path.basename(path)[: -len(".jsonl")]
    title = None
    cwd = None
    first_prompt = None      # first prompt of any kind (may be a bare slash command)
    first_substantive = None  # first prompt with real prose, for display
    n_prompts = 0
    prompt_parts = []
    prompt_len = 0
    body_parts = []
    body_len = 0
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        log = chat_log.Rows(f)
        for d in log:
            t = d.get("type")
            if t in ("ai-title", "summary"):
                # Current Claude Code writes {"type":"ai-title","aiTitle":...};
                # older transcripts used {"type":"summary","summary":...}.
                s = d.get("aiTitle") or d.get("summary")
                if s:
                    title = s  # keep the latest one as the title
                continue
            if t == "last-prompt":
                continue
            if cwd is None and d.get("cwd"):
                cwd = d["cwd"]
            if t == "user":
                if d.get("isMeta") or d.get("isSidechain"):
                    continue
                human = strip_wrappers(chat_log.text_of(d.get("message", {}).get("content")))
                if human:
                    n_prompts += 1
                    if first_prompt is None:
                        first_prompt = human
                    if first_substantive is None and not is_bare_command(human):
                        first_substantive = human
                    if prompt_len < BODY_CAP:
                        prompt_parts.append(human)
                        prompt_len += len(human)
            elif t == "assistant":
                if d.get("isSidechain"):
                    continue
                txt = chat_log.text_of(d.get("message", {}).get("content"))
                if txt and body_len < BODY_CAP:
                    body_parts.append(txt)
                    body_len += len(txt)

    return {
        "id": sid,
        "title": title,
        # Display fields are capped; scoring reads ``prompts``, up to BODY_CAP characters.
        "first_prompt": rank.cap(first_substantive or first_prompt),
        "n_prompts": n_prompts,
        "modified": os.path.getmtime(path),
        "path": path,
        "size": os.path.getsize(path),
        "cwd": cwd,
        # Helper agents' transcripts sit next to the session, in <id>/subagents/.
        "subagents": sorted(glob.glob(os.path.join(os.path.dirname(path), sid, "subagents", "*.jsonl"))),
        "prompts": "\n".join(prompt_parts),
        "body": "\n".join(body_parts),
        "bad_lines": log.bad,
    }


def find(scope, query):
    """The rows of the sessions in scope, scored against query."""
    dirs = session_dirs(scope.roots or [], scope.subdirs, scope.roots is None)
    if not dirs:
        return []
    files = [os.path.join(d, f) for d in dirs for f in os.listdir(d) if f.endswith(".jsonl")]
    # Each mtime is read once: a file can be gone by the time it is parsed.
    modified = {p: os.path.getmtime(p) for p in files}
    files = [p for p in files if scope.in_window(modified[p])]
    sessions, unreadable = [], []
    for p in files:
        try:
            s = parse_session(p)
        except OSError as e:
            # Its cwd is inside the file, so it is not checked against the roots.
            unreadable.append(adapter_lib.unreadable_row(NAME, p, modified[p], e.strerror or str(e)))
            continue
        if scope.in_roots(s.get("cwd")) or (not s.get("cwd") and folder_is_root(s, scope.roots)):
            sessions.append(s)
    ranked, _ = rank.pick(sessions, sessions, query, WEIGHTS)
    current = os.environ.get("CLAUDE_CODE_SESSION_ID", "")
    return [adapter_lib.session_row(NAME, id=s["id"], cwd=s["cwd"], title=s["title"],
                                    first_prompt=s["first_prompt"], prompts=s["n_prompts"],
                                    score=s["score"], path=s["path"], size=s["size"],
                                    subagents=s["subagents"], active=s["modified"],
                                    current=bool(current) and s["id"] == current,
                                    notes=chat_log.skipped_note(s["bad_lines"]))
            for s in ranked] + unreadable
