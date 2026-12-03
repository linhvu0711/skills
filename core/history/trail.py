#!/usr/bin/env python3
"""Print the record behind some lines of code: the commits, their PRs, and the issues.

    trail.py <file>[:<start>[-<end>]]

Run it from the repo's top folder, so a path matches GitHub's. It asks `git log -L` for every commit that
changed the lines, newest first, or `git log --follow` for a whole file,
which follows its renames, and GitHub for the PR of each commit. More than
10 commits: it keeps the 9 newest and the oldest, which made the lines, with
a line `skipped <k> commits` between them. It reads each list of a PR to its
last page: closing issues, reviews, each review's comments, and comments.
One block per commit:

    commit <sha7> <date> <author>: <subject>
      <each line of the commit body>
      PR #<n> <title> <url>
        body: <the PR body>
        review @<login> <state>: <the review body>
        review comment @<login> on <file>: <the comment>
        comment @<login>: <the PR comment>
        issue #<n> <title> <url>
          body: <the issue body>

or `  no PR found` in place of the PR lines, or `  PR #<n> (as above)` for a
PR an earlier block showed. Review comments on other files
are left out. Each PR, review, comment, and issue body is one line, cut at
400 characters with ` [cut]`. Exits 0. Line numbers are the file's on disk:
each one is mapped to its line at HEAD through `git diff -U0 HEAD`, and git
reads the lines at HEAD. Lines in the range that differ from HEAD come first,
as `Not committed yet: <file>:<lines>`, and only the rest are traced.

A file on neither disk nor HEAD, or a line past the end of the file on
disk: prints `No such code: <target>` and exits 2. A file HEAD does not have,
or a range whose every line differs from HEAD: prints `No commits: <target> is not committed
yet.` and exits 0, with no gh call. The first gh call that fails ends the gh
calls: that commit and the later ones get no PR lines, and the last line is
`GitHub: not reached: <gh's error line>. Commits from <sha7> on are git only.`
"""
import argparse
import importlib.util
import json
import os
import re
import subprocess
import sys

# Loaded by path: `python3 -I` leaves the script's folder off sys.path.
_spec = importlib.util.spec_from_file_location("gh", os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "github", "gh.py"))
GH = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(GH)

CUT = 400
KEEP = 10
PAGE = "pageInfo { hasNextPage endCursor }"
ISSUE = "number title url body"
COMMENT = "author { login } body"
REVIEW_COMMENT = "path body"
REVIEW = f"id author {{ login }} state body comments(first: 100) {{ nodes {{ {REVIEW_COMMENT} }} {PAGE} }}"
QUERY = f"""query($owner: String!, $name: String!, $oid: GitObjectID!) {{
  repository(owner: $owner, name: $name) {{
    object(oid: $oid) {{
      ... on Commit {{
        associatedPullRequests(first: 1) {{
          nodes {{
            id number title url body
            closingIssuesReferences(first: 100) {{ nodes {{ {ISSUE} }} {PAGE} }}
            reviews(first: 100) {{ nodes {{ {REVIEW} }} {PAGE} }}
            comments(first: 100) {{ nodes {{ {COMMENT} }} {PAGE} }}
          }}
        }}
      }}
    }}
  }}
}}"""


def git(*args):
    r = subprocess.run(["git", *args], capture_output=True, text=True)
    if r.returncode != 0:
        sys.exit(f"stop: git failed: {r.stderr.strip() or f'git exited {r.returncode}'}")
    return r.stdout


def lines_in(path):
    """How many lines the file has on disk and at HEAD; None where it is not."""
    disk = None
    if os.path.isfile(path):
        with open(path, encoding="utf-8", errors="replace") as f:
            disk = len(f.read().splitlines())
    r = subprocess.run(["git", "show", f"HEAD:./{path}"], capture_output=True, text=True)
    head = len(r.stdout.splitlines()) if r.returncode == 0 else None
    return disk, head


def to_head(path, start, end):
    """Map lines start..end of the file on disk to HEAD: (the HEAD lines, the
    lines on disk that differ from HEAD). Reads the hunks of `git diff -U0`."""
    hunks = []
    for m in re.finditer(r"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@", git("diff", "-U0", "HEAD", "--", path), re.M):
        a, b, c, d = int(m[1]), int(m[2] or 1), int(m[3]), int(m[4] or 1)
        # A hunk with no lines on one side names the line before it.
        hunks.append((a + (b == 0), b, c + (d == 0), d))
    head, changed = [], []
    for w in range(start, end + 1):
        shift, differs = 0, False
        for a, b, c, d in hunks:
            if w < c:
                break
            if w < c + d:
                differs = True
                break
            shift = (a + b) - (c + d)
        if differs:
            changed.append(w)
        else:
            head.append(w + shift)
    return head, changed


def runs(lines):
    """[2, 3, 4, 7] as [(2, 4), (7, 7)]."""
    out = []
    for n in lines:
        if out and out[-1][1] == n - 1:
            out[-1][1] = n
        else:
            out.append([n, n])
    return [tuple(r) for r in out]


def spans(lines):
    """[2, 3, 4, 7] as `2-4, 7`."""
    return ", ".join(f"{a}" if a == b else f"{a}-{b}" for a, b in runs(lines))


def commits(path, runs):
    """Each commit that changed the runs of HEAD lines, or the whole file when
    runs is None, newest first, as (sha, day, author, subject, body)."""
    fmt = ["-s", "--date=short", "--format=%H%x1f%ad%x1f%an%x1f%s%x1f%b%x1e"]
    if runs is None:
        out = git("log", "--follow", *fmt, "--", path)
    else:
        out = git("log", *[f"-L{a},{b}:{path}" for a, b in runs], *fmt)
    return [tuple(rec.strip("\n").split("\x1f")) for rec in out.split("\x1e") if rec.strip()]


def one_line(text):
    text = " ".join((text or "").split())
    return text if len(text) <= CUT else text[:CUT] + " [cut]"


def login(node):
    return (node.get("author") or {}).get("login", "ghost")


def pr_lines(pr, path):
    lines = [f"  PR #{pr['number']} {pr['title']} {pr['url']}"]
    if one_line(pr.get("body")):
        lines.append(f"    body: {one_line(pr['body'])}")
    for review in pr["reviews"]["nodes"]:
        if one_line(review.get("body")):
            lines.append(f"    review @{login(review)} {review['state']}: {one_line(review['body'])}")
        for c in review["comments"]["nodes"]:
            if c["path"] == path:
                lines.append(f"    review comment @{login(review)} on {path}: {one_line(c['body'])}")
    for c in pr["comments"]["nodes"]:
        lines.append(f"    comment @{login(c)}: {one_line(c['body'])}")
    for issue in pr["closingIssuesReferences"]["nodes"]:
        lines.append(f"    issue #{issue['number']} {issue['title']} {issue['url']}")
        if one_line(issue.get("body")):
            lines.append(f"      body: {one_line(issue['body'])}")
    return lines


def rest(conn, node_id, kind, field, fields):
    """Add the pages after the first to the list conn, field of the node
    node_id, a kind such as PullRequest, asked for by the node's id."""
    while conn["pageInfo"]["hasNextPage"]:
        q = (f"query($id: ID!, $after: String!) {{ node(id: $id) {{ ... on {kind} {{ "
             f"{field}(first: 100, after: $after) {{ nodes {{ {fields} }} {PAGE} }} }} }} }}")
        page = json.loads(GH.run("api", "graphql", "-f", f"id={node_id}",
                                 "-f", f"after={conn['pageInfo']['endCursor']}", "-f", f"query={q}"))["data"]["node"][field]
        conn["nodes"] += page["nodes"]
        conn["pageInfo"] = page["pageInfo"]


def pr_of(owner, name, sha):
    """The PR GitHub ties to the commit, with each list read to its end, or None."""
    data = json.loads(GH.run("api", "graphql", "-F", f"owner={owner}", "-F", f"name={name}",
                            "-F", f"oid={sha}", "-f", f"query={QUERY}"))["data"]
    obj = (data.get("repository") or {}).get("object") or {}
    nodes = (obj.get("associatedPullRequests") or {}).get("nodes") or []
    if not nodes:
        return None
    pr = nodes[0]
    rest(pr["closingIssuesReferences"], pr["id"], "PullRequest", "closingIssuesReferences", ISSUE)
    rest(pr["reviews"], pr["id"], "PullRequest", "reviews", REVIEW)
    rest(pr["comments"], pr["id"], "PullRequest", "comments", COMMENT)
    for review in pr["reviews"]["nodes"]:
        rest(review["comments"], review["id"], "PullRequestReview", "comments", REVIEW_COMMENT)
    return pr


def parse(target):
    """(path, start, end); start and end are None for a whole file."""
    path, sep, lines = target.rpartition(":")
    if not sep or not re.fullmatch(r"\d+(-\d+)?", lines):
        return target, None, None
    start, _, end = lines.partition("-")
    start, end = int(start), int(end or start)
    if not path or start < 1 or end < start:
        raise ValueError(target)
    return path, start, end


def main():
    ap = argparse.ArgumentParser(
        description=__doc__.splitlines()[0],
        epilog="Exits 0, or 2 with `No such code: <target>`, or 2 on a wrong command line.")
    ap.add_argument("target", help="<file>[:<start>[-<end>]]")
    target = ap.parse_args().target
    try:
        path, start, end = parse(target)
    except ValueError:
        ap.error(f"bad line range: {target}")
    disk, head = lines_in(path)
    known = disk if disk is not None else head
    if known is None or (end or 0) > known:
        print(f"No such code: {target}")
        sys.exit(2)
    if head is None:
        print(f"No commits: {target} is not committed yet.")
        return
    traced = None
    if start is not None:
        mapped, changed = to_head(path, start, end)
        if not mapped:
            print(f"No commits: {target} is not committed yet.")
            return
        if changed:
            print(f"Not committed yet: {path}:{spans(changed)}")
        # One -L per run, so a HEAD line the edit replaced or deleted is not traced.
        traced = runs(mapped)
    found = commits(path, traced)
    skipped = max(0, len(found) - KEEP)
    if skipped:
        found = found[:KEEP - 1] + found[-1:]
    repo, failed, shown = None, None, set()
    for i, (sha, day, author, subject, body) in enumerate(found):
        if skipped and i == KEEP - 1:
            print(f"skipped {skipped} commits")
        print(f"commit {sha[:7]} {day} {author}: {subject}")
        for line in body.splitlines():
            if line.strip():
                print(f"  {line}")
        if failed:
            continue
        try:
            repo = repo or GH.run("repo", "view", "--json", "nameWithOwner", "-q", ".nameWithOwner").strip().split("/", 1)
            pr = pr_of(*repo, sha)
        except GH.GhError as e:
            failed = (str(e), sha[:7])
            continue
        if not pr:
            print("  no PR found")
        elif pr["number"] in shown:
            print(f"  PR #{pr['number']} (as above)")
        else:
            shown.add(pr["number"])
            print("\n".join(pr_lines(pr, path)))
    if failed:
        print(f"GitHub: not reached: {failed[0]}. Commits from {failed[1]} on are git only.")


if __name__ == "__main__":
    main()
