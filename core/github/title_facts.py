#!/usr/bin/env python3
"""title_facts.py: what a repo says and shows about its titles.

titles.md picks a title's shape from these facts. Nothing is saved, so a rule
the repo writes down later counts at the next run.

Usage:
  title_facts.py <owner/repo> pr|issue
      One JSON object:
      rules   the lines about titles in the files of the default branch that
              can hold a title rule: the agent files, CODING_STANDARDS.md,
              CONTRIBUTING.md, the PR and issue templates, a commitlint or
              semantic PR config, and the workflows. Each as
              {"path", "line", "text"}: the text is that line and the 20
              after it, with a later line about titles among them joined to it.
              A commitlint or semantic PR config is one rule, whole.
      titles  the newest titles of merged PRs, or of issues, up to 30, newest
              first, a bot's left out. Empty when people wrote fewer than 5 of
              the newest 100, too few to show a shape.

Exit: 0 done; 1 stop, with `stop: <why>` on stderr; 2 a wrong command line.
"""

import argparse
import importlib.util
import json
import os
import re
import shutil
import sys

# Loaded by path: `python3 -I` leaves the script's folder off sys.path.
_spec = importlib.util.spec_from_file_location("gh", os.path.join(os.path.dirname(os.path.realpath(__file__)), "gh.py"))
GH = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(GH)

# In these folders only a file by one of the RULE_FILE names can hold a rule.
NAMED_FOLDERS = ["", ".github", "docs"]
WORKFLOWS = ".github/workflows"
FOLDERS = [*NAMED_FOLDERS, WORKFLOWS, ".github/ISSUE_TEMPLATE", ".github/PULL_REQUEST_TEMPLATE"]
# The config of a title check. Its lines need not say title, as `types: [feat]`.
CONFIG_FILE = re.compile(r".*commitlint.*|semantic\.ya?ml", re.I)
RULE_FILE = re.compile(r"(agents|claude|coding_standards|contributing|pull_request_template|issue_template)\.\w+"
                       rf"|{CONFIG_FILE.pattern}", re.I)
CHECK = r"commitlint|conventional.commit|semantic.(pull|pr\b)"
ABOUT = re.compile(rf"\btitles?\b|{CHECK}", re.I)
# A workflow names titles of its own too, such as a release's.
ABOUT_IN_WORKFLOW = re.compile(rf"(?<![a-z])(pr|pull[ _.-]?request|issue)s?[ _.-]titles?(?![a-z])|{CHECK}", re.I)
AFTER = 20
TITLES = {"pr": "pullRequests(states: MERGED, ", "issue": "issues("}
MIN_TITLES = 5
MAX_TITLES = 30


def ask(repo, fields):
    """The repository's `fields`, a dict, from GitHub."""
    owner, name = repo.split("/")
    query = "query($owner: String!, $name: String!) { repository(owner: $owner, name: $name) { %s } }" % fields
    out = GH.stop(f"read {repo}", "api", "graphql", "-F", f"owner={owner}", "-F", f"name={name}", "-f", f"query={query}")
    return json.loads(out)["data"]["repository"]


def rule_paths(got):
    for i, folder in enumerate(FOLDERS):
        for entry in (got.get(f"d{i}") or {}).get("entries", []):
            if entry["type"] == "blob" and (folder not in NAMED_FOLDERS or RULE_FILE.fullmatch(entry["name"])):
                yield os.path.join(folder, entry["name"])


def rules_in(path, text):
    folder, name = os.path.split(path)
    if folder in NAMED_FOLDERS and CONFIG_FILE.fullmatch(name):
        return [{"path": path, "line": 1, "text": text.rstrip("\n")}]
    about = ABOUT_IN_WORKFLOW if folder == WORKFLOWS else ABOUT
    lines = text.splitlines()
    rules, end = [], 0
    for i, line in enumerate(lines):
        if not about.search(line):
            continue
        if i >= end:
            rules.append({"path": path, "line": i + 1})
        end = i + 1 + AFTER
        rules[-1]["text"] = "\n".join(lines[rules[-1]["line"] - 1:end])
    return rules


def main():
    parser = argparse.ArgumentParser(description="Print what a repo says and shows about its titles.")
    parser.add_argument("repo", help="owner/repo")
    parser.add_argument("kind", choices=sorted(TITLES))
    args = parser.parse_args()
    if not re.fullmatch(r"[^/\s]+/[^/\s]+", args.repo):
        parser.error(f"the repo is owner/repo, got: {args.repo}")
    if not shutil.which("gh"):
        sys.exit("stop: gh is not installed")

    folders = " ".join(f'd{i}: object(expression: "HEAD:{folder}") {{ ... on Tree {{ entries {{ name type }} }} }}'
                       for i, folder in enumerate(FOLDERS))
    got = ask(args.repo, folders + f" titles: {TITLES[args.kind]}first: 100, orderBy: {{field: CREATED_AT, direction: DESC}})"
                                   " { nodes { title author { __typename } } }")
    paths = list(rule_paths(got))
    texts = ask(args.repo, " ".join(f'f{i}: object(expression: {json.dumps(f"HEAD:{path}")}) {{ ... on Blob {{ text }} }}'
                                    for i, path in enumerate(paths))) if paths else {}
    rules = [rule for i, path in enumerate(paths) for rule in rules_in(path, texts[f"f{i}"].get("text") or "")]
    # A deleted account's author is null, and it was a person's.
    people = [node["title"] for node in got["titles"]["nodes"] if (node["author"] or {}).get("__typename") != "Bot"]
    titles = people[:MAX_TITLES] if len(people) >= MIN_TITLES else []
    print(json.dumps({"rules": rules, "titles": titles}, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
