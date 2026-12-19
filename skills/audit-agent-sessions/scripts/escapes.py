#!/usr/bin/env python3
"""The escapes of a retro window: merged PRs whose lines a later fix changed.

A merged PR escaped when a later commit whose subject starts with `fix` or
`revert` changed one of its lines, found by `git blame` on the lines the fix
removed or changed. A fix counts against any PR merged before the fix
reached the default branch, except its own. A commit maps to its PR by the
PR's commits and merge commit, or, for a commit a rebase merge rewrote, by
GitHub's PR for it. A PR is merged by ship when a transcript holds ship's
`MERGED <url>` line; every other PR is merged another way.

    escapes.py <owner/repo> --transcripts DIR --since D [--until D]

Run it in the repo's checkout. It fetches the default branch first and
changes no file in the tree.

It prints {"state", "error", "left_out", "ship": {"escapes", "merged"},
"other": {...}, "rows": [{"pr", "url", "title", "by", "fixes": [{"sha",
"subject"}], "days", "test"}], "lines": [...]}. `state` is `counted`,
`no_fixes` (no fix commit reached the default branch from --since on), or
`gh_failed`, with `error` gh's last line. A PR merged in the last 7 days
before --until has had no time to need a fix: it is left out of both rates
and counted in `left_out`.
`lines` is what the report shows, as it is.
A git call that fails stops with `stop: git could not <what>: <git's last
line>` on stderr and exit 1.
"""

import argparse
import datetime as dt
import importlib.util
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
FIX_SUBJECT = re.compile(r"^(fix|revert)", re.IGNORECASE)
HUNK = re.compile(r"^@@ -(\d+)(?:,(\d+))? ")
LEFT_OUT_DAYS = 7


# Loaded by path: `python3 -I` leaves the script's folder off sys.path.
def load(name, *path):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, *path))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


GITHUB = load("github", "github.py")
GH = GITHUB.GH
SIZE = load("size", "..", "..", "..", "core", "sizing", "size.py")


def git(what, *args):
    done = subprocess.run(["git", *args], capture_output=True, text=True, errors="surrogateescape")
    if done.returncode != 0:
        lines = [l for l in done.stderr.splitlines() if l.strip()]
        sys.exit(f"stop: git could not {what}: {lines[-1] if lines else f'git exited {done.returncode}'}")
    return done.stdout


def when(stamp):
    return dt.datetime.fromisoformat(stamp.replace("Z", "+00:00"))


def fix_commits(branch, since):
    # A commit reaches the branch when its merge does, so the fixes of the window
    # are what the branch gained since its first-parent tip at the window start,
    # whatever their own dates; --since would read commit dates.
    start = git("find the branch at the window start", "rev-list", "-1", "--first-parent",
                f"--before={since} 00:00:00", branch).strip()
    # The subject alone decides: a body line that starts with "fix" is no fix.
    log = git("list the fix commits", "log", f"{start}..{branch}" if start else branch, "--no-merges",
              "--format=%H%x09%P%x09%cI%x09%s")
    fixes = []
    for line in reversed(log.splitlines()):
        sha, parents, stamp, subject = line.split("\t", 3)
        if parents and FIX_SUBJECT.match(subject):
            fixes.append({"sha": sha, "at": when(stamp), "subject": subject})
    return fixes


def blamed(sha):
    """The commits that last wrote each line the fix removed or changed."""
    owners, path, header = set(), None, False
    for line in git(f"read fix {sha[:7]}", "diff", "-U0", "--no-color", f"{sha}^", sha).splitlines():
        # A removed line "-- x" shows as "--- x", so a header counts only before the file's first hunk.
        if line.startswith("diff --git "):
            header = True
            continue
        if header and line.startswith("--- "):
            path = SIZE.header_path(line[4:], "a")
            continue
        m = HUNK.match(line)
        if not m:
            continue
        header = False
        if path is None:
            continue
        start, count = int(m.group(1)), int(m.group(2) or 1)
        if count == 0:
            continue
        porcelain = git(f"blame {path} before {sha[:7]}", "blame", "--porcelain", "-L",
                        f"{start},{start + count - 1}", f"{sha}^", "--", path)
        owners.update(l.split()[0] for l in porcelain.splitlines() if re.match(r"^[0-9a-f]{40} ", l))
    return owners


def added_test(sha):
    names = git(f"read fix {sha[:7]}", "diff", "--name-only", "--diff-filter=AM", "-z", f"{sha}^", sha)
    return any(SIZE.is_test(n) for n in names.split("\0") if n)


def rate(label, side):
    a, b = side["escapes"], side["merged"]
    return f"{label} {a} of {b} ({round(100 * a / b)}%)" if b else f"{label} 0 of 0"


def report(state, error=None, left_out=0, prs=(), rows=()):
    ship = {"escapes": sum(r["by"] == "ship" for r in rows), "merged": sum(p["by"] == "ship" for p in prs)}
    other = {"escapes": len(rows) - ship["escapes"], "merged": len(prs) - ship["merged"]}
    if state == "no_fixes":
        lines = ["Escapes: not counted, no fix commits"]
    elif state == "gh_failed":
        lines = [f"Escapes: not counted, {error}"]
    elif not rows:
        lines = [f"Escapes: none in {len(prs)} merged PRs"]
    else:
        lines = [rate("merged by ship", ship), rate("merged another way", other)]
        for r in rows:
            fixed = ", ".join(f["sha"] for f in r["fixes"])
            lines.append(f"#{r['pr']} {r['title']} · fixed by {fixed} · {r['days']} days · "
                         + ("test added" if r["test"] else "no test"))
    if left_out:
        lines.append(f"left out: {left_out} merged in the last {LEFT_OUT_DAYS} days")
    return {"state": state, "error": error, "left_out": left_out, "ship": ship, "other": other,
            "rows": list(rows), "lines": lines}


def escapes(args):
    try:
        return count(args)
    except GH.GhError as e:
        return report("gh_failed", str(e))


def rebased_owner(repo, oid, by_number, since):
    """The window's PR a rebase merge rewrote this commit for, or None.

    A rebase merge writes new commits on the default branch, so only the last
    is the PR's merge commit. GitHub still knows their PR; ask only for a
    commit made in the window, since older ones belong to no PR in it.
    """
    if when(git(f"read {oid[:7]}", "log", "-1", "--format=%cI", oid).strip()) < since:
        return None
    return next((by_number[p["number"]] for p in GITHUB.merged_prs(repo, oid) if p["number"] in by_number), None)


def arrived(repo, fix, own):
    """When the fix reached the default branch: its PR's merge, days after its commit at times."""
    if "arrived" not in fix:
        merges = [own["at"]] if own else [when(p["merged_at"]) for p in GITHUB.merged_prs(repo, fix["sha"])]
        fix["arrived"] = max([fix["at"]] + merges)
    return fix["arrived"]


def count(args):
    until = dt.date.fromisoformat(args.until) if args.until else dt.date.today()
    since = dt.datetime.fromisoformat(f"{args.since}T00:00:00").astimezone()
    default = GH.run("repo", "view", args.repo, "--json", "defaultBranchRef",
                     "-q", ".defaultBranchRef.name").strip()
    merged = json.loads(GH.run("pr", "list", "--repo", args.repo, "--state", "merged",
                               "--search", f"merged:{args.since}..{until.isoformat()}", "--limit", "1000",
                               "--json", "number,url,title,mergedAt,mergeCommit,commits"))
    git(f"fetch {default}", "fetch", "--quiet", "origin", default)

    texts = GITHUB.transcripts(args.transcripts)
    owner, counted, left_out = {}, [], 0
    for pr in merged:
        pr["at"] = when(pr["mergedAt"])
        for c in pr.get("commits") or []:
            owner[c["oid"]] = pr
        if pr.get("mergeCommit"):
            owner[pr["mergeCommit"]["oid"]] = pr
        if (until - pr["at"].astimezone(dt.timezone.utc).date()).days < LEFT_OUT_DAYS:
            left_out += 1
            continue
        line = re.compile(r"MERGED https://" + GITHUB.url_pattern(args.repo, "pull", pr["number"]).pattern
                          + r"(?=\s|$)", re.IGNORECASE | re.MULTILINE)
        pr["by"] = "ship" if any(line.search(t) for t in texts.values()) else "other"
        counted.append(pr)

    fixes = fix_commits(f"origin/{default}", args.since)
    if not fixes:
        return report("no_fixes", left_out=left_out, prs=counted)
    by_number = {pr["number"]: pr for pr in merged}
    hits = {}
    for fix in fixes:
        if fix["sha"] not in owner:
            owner[fix["sha"]] = rebased_owner(args.repo, fix["sha"], by_number, since)
        own = owner[fix["sha"]]
        for oid in blamed(fix["sha"]):
            if oid not in owner:
                owner[oid] = rebased_owner(args.repo, oid, by_number, since)
            pr = owner[oid]
            if pr and pr is not own and pr in counted and pr["at"] < arrived(args.repo, fix, own):
                hits.setdefault(pr["number"], (pr, []))[1].append(fix)
    rows = []
    for number in sorted(hits):
        pr, found = hits[number]
        merged_day = pr["at"].astimezone(dt.timezone.utc).date()
        rows.append({"pr": number, "url": pr["url"], "title": pr["title"], "by": pr["by"],
                     "fixes": [{"sha": f["sha"][:7], "subject": f["subject"]} for f in found],
                     "days": (min(f["arrived"] for f in found).astimezone(dt.timezone.utc).date() - merged_day).days,
                     "test": any(added_test(f["sha"]) for f in found)})
    return report("counted", left_out=left_out, prs=counted, rows=rows)


def main():
    ap = argparse.ArgumentParser(description="Count the merged PRs a later fix changed.")
    ap.add_argument("repo")
    ap.add_argument("--transcripts", required=True)
    ap.add_argument("--since", required=True)
    ap.add_argument("--until")
    print(json.dumps(escapes(ap.parse_args()), ensure_ascii=False))


if __name__ == "__main__":
    main()
