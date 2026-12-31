#!/usr/bin/env python3
"""Time a repo's GitHub Actions runs: how long each job waits for a machine,
how long its setup, its work, each step, and the whole job take, how long
a PR commit waits for its last result, and which runs needed a re-run.

    ci_times.py <owner/repo> [--rules <file>] [--protection <file>]
                [--setup <step name>]...

Reads up to 50 finished runs of each workflow on the default branch, from its
newest 100 runs, with `gh`, then each run's jobs, a few calls at a time. When
that gives fewer than 150 runs in all, it takes more per workflow, from its
newest 300, until it holds 150 or no more are there; `per_workflow` is the
number it took up to. A finished run ended success, failure, or timed_out. Counted per workflow, so one that runs on
every comment does not push out the one that runs the tests. Prints one JSON
object:

    {"repo", "per_workflow", "workflows", "runs", "from", "to",
     "pr_result": {"results", "p50", "p95", "required", "untimed"},
     "jobs": [{"workflow", "workflow_id", "job", "runs", "wait": {"p50", "p95"},
               "setup": {"p50", "p95"}, "work": {"p50", "p95"},
               "total": {"p50", "p95"}, "slowest",
               "steps": [{"name", "p50", "p95"}]}],
     "reruns": [{"run", "workflow", "attempts", "conclusion", "failed_first"}]}

A job is keyed by its workflow's id, so two workflow files that share a
name keep apart; `workflow_id` tells them apart. Times are whole seconds. A job's wait is its start minus its creation, the
time it sat in the queue for a machine. Setup is the sum of a run's setup
steps: `Set up job`, `Complete job`, a step whose name starts with `Post `,
`Run actions/checkout`, `Run actions/setup-`, or `Run actions/cache`, and
each step a `--setup` names. Work is the job's total minus its setup, taken
per run before any percentile, since percentiles do not add. Skipped and
cancelled jobs and skipped steps are left out of the job times.

A PR result is one batch of pull request runs on one commit, from the
creation of its first run to the end of its last required job, or of its last
job when no check is required. `required` lists the checks the branch
requires: --rules holds its ruleset rules, one JSON object per line, and
--protection its classic protection. `untimed` lists each required check that
no job read here reports, such as another app's. A run on the same commit
that starts after the batch ends, or a second run of a workflow the batch
already holds, as when a draft is marked ready, starts a new result. A commit
gives no result when one of its PR runs was cancelled, has not ended, waits
for approval, or was re-run, since the time left would be too short, or would
count the hours before a person pressed the button. A batch that lacks a
required job that other runs report gives none either. With no required
check, a commit gives one result, its longest batch, since a label or an edit
runs only small workflows again; and a commit older than the runs read of any
PR workflow gives none, since that workflow's part of it was not read.

A percentile is nearest rank, so each one is a real run's time. With no PR
result, `pr_result` has no p50 and p95; with no runs, `runs` is 0 and `jobs`
and `reruns` are []. A re-run's `failed_first` names the jobs that failed on
its first attempt. Lists come in pages of 100; every page of jobs and
workflows is read.

A gh call that fails stops with `stop: gh could not <what>: <gh's last
line>` on stderr and exit 1.
"""

import argparse
import concurrent.futures
import datetime as dt
import importlib.util
import json
import math
import os

# Loaded by path: `python3 -I` leaves the script's folder off sys.path.
_spec = importlib.util.spec_from_file_location("gh", os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "..", "..", "core", "github", "gh.py"))
GH = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(GH)

FINISHED = {"success", "failure", "timed_out"}
# None is a run that has not ended.
CUT_SHORT = {"cancelled", "action_required", "stale", "startup_failure", None}
PR_EVENTS = {"pull_request", "pull_request_target"}
LEFT_OUT = {"skipped", "cancelled"}
SETUP_NAMES = {"Set up job", "Complete job"}
SETUP_STARTS = ("Post ", "Run actions/checkout", "Run actions/setup-", "Run actions/cache")
PAGE = 100
PER_WORKFLOW = 50
AT_LEAST = 150
MORE_PAGES = (2, 3)
# GitHub refuses a burst of calls, so only a few run at once.
AT_ONCE = 6


def gh(what, *args):
    return json.loads(GH.stop(what, *args))


def when(stamp):
    return dt.datetime.fromisoformat(stamp.replace("Z", "+00:00"))


def seconds(start, end):
    return int((when(end) - when(start)).total_seconds())


def rank(values, p):
    ordered = sorted(values)
    return ordered[math.ceil(p / 100 * len(ordered)) - 1]


def spread(values):
    return {"p50": rank(values, 50), "p95": rank(values, 95)}


def side_by_side(call, items):
    with concurrent.futures.ThreadPoolExecutor(AT_ONCE) as pool:
        return list(pool.map(call, items))


def pages(path, key, what):
    items, page = [], 1
    while True:
        found = gh(what, "api", f"repos/{path}?per_page={PAGE}&page={page}")[key]
        items += found
        if len(found) < PAGE:
            return items
        page += 1


def jobs_of(repo, path, what):
    return pages(f"{repo}/actions/runs/{path}/jobs", "jobs", what)


def workflows_of(repo):
    """The workflows whose file is on the default branch, and those GitHub
    runs with no file, such as a default CodeQL setup."""
    files = {f["path"] for f in gh("list the workflow files", "api", f"repos/{repo}/contents/.github/workflows")}
    return [
        w["id"] for w in pages(f"{repo}/actions/workflows", "workflows", "list the workflows")
        if w["path"] in files or not w["path"].startswith(".github/")
    ]


def newest_runs(repo, workflow, page):
    return gh(f"list the runs of workflow {workflow}", "api", f"repos/{repo}/actions/workflows/{workflow}/runs?per_page={PAGE}&page={page}")["workflow_runs"]


def finished(found):
    # By id: a run that starts between two calls moves another onto the next page.
    return list({run["id"]: run for run in found if run["conclusion"] in FINISHED}.values())


def read_runs(repo):
    """Each workflow's newest runs, and how many finished ones to take of each."""
    workflows = workflows_of(repo)
    found = side_by_side(lambda w: newest_runs(repo, w, 1), workflows)

    def total(limit):
        return sum(min(len(finished(runs)), limit) for runs in found)

    if total(PER_WORKFLOW) < AT_LEAST:
        for page in MORE_PAGES:
            found = side_by_side(
                lambda pair: pair[1] + newest_runs(repo, pair[0], page) if len(pair[1]) == PAGE * (page - 1) else pair[1],
                list(zip(workflows, found)),
            )
    limit = next((n for n in range(PER_WORKFLOW, AT_LEAST) if total(n) >= AT_LEAST), AT_LEAST)
    return found, limit


def read_since(found, kept, limit):
    """When the runs read of a workflow start, or None when all were read."""
    if len(kept) == limit:
        return kept[-1]["created_at"]
    return found[-1]["created_at"] if found and len(found) % PAGE == 0 else None


def required_checks(rules, protection):
    names = set()
    if rules:
        with open(rules) as f:
            for line in filter(str.strip, f):
                rule = json.loads(line)
                if rule["type"] == "required_status_checks":
                    names |= {c["context"] for c in rule["parameters"]["required_status_checks"]}
    if protection:
        with open(protection) as f:
            classic = (json.load(f) or {}).get("required_status_checks") or {}
        names |= set(classic.get("contexts") or [])
    return names


def is_setup(name, named):
    return name in SETUP_NAMES or name in named or name.startswith(SETUP_STARTS)


def time_jobs(runs, jobs_by_run, named):
    table = {}
    for run in runs:
        for job in jobs_by_run[run["id"]]:
            if job.get("conclusion") in LEFT_OUT or not job.get("started_at") or not job.get("completed_at"):
                continue
            key = (run["workflow_id"], run["name"], job["name"])
            row = table.setdefault(key, {"wait": [], "setup": [], "work": [], "total": [], "steps": {}})
            total = seconds(job["started_at"], job["completed_at"])
            setup = 0
            for step in sorted(job.get("steps") or [], key=lambda s: s["number"]):
                if step.get("conclusion") == "skipped" or not step.get("started_at") or not step.get("completed_at"):
                    continue
                took = seconds(step["started_at"], step["completed_at"])
                row["steps"].setdefault(step["name"], []).append(took)
                if is_setup(step["name"], named):
                    setup += took
            row["wait"].append(seconds(job["created_at"], job["started_at"]))
            row["setup"].append(setup)
            row["work"].append(total - setup)
            row["total"].append(total)
    return [
        {
            "workflow": workflow,
            "workflow_id": workflow_id,
            "job": job,
            "runs": len(row["total"]),
            "wait": spread(row["wait"]),
            "setup": spread(row["setup"]),
            "work": spread(row["work"]),
            "total": spread(row["total"]),
            "slowest": max(row["total"]),
            "steps": [{"name": name, **spread(times)} for name, times in row["steps"].items()],
        }
        for (workflow_id, workflow, job), row in table.items()
    ]



def pr_batches(runs):
    by_commit = {}
    for run in runs:
        if run["event"] in PR_EVENTS:
            by_commit.setdefault(run["head_sha"], []).append(run)
    batches = []
    for same in by_commit.values():
        batch, end = [], None
        for run in sorted(same, key=lambda r: when(r["created_at"])):
            if batch and (when(run["created_at"]) > when(end) or run["workflow_id"] in {r["workflow_id"] for r in batch}):
                batches.append(batch)
                batch = []
            end = max(end, run["updated_at"], key=when) if batch else run["updated_at"]
            batch.append(run)
        batches.append(batch)
    return batches


def time_pr_results(runs, jobs_by_run, required, no_result):
    batches = [b for b in pr_batches(runs) if b[0]["head_sha"] not in no_result]
    timed = required & {job["name"] for run in runs if run["event"] in PR_EVENTS for job in jobs_by_run[run["id"]]}
    results = []
    for batch in batches:
        jobs = [job for run in batch for job in jobs_by_run[run["id"]] if job.get("completed_at")]
        if required:
            jobs = [job for job in jobs if job["name"] in timed]
            if not timed or {job["name"] for job in jobs} != timed:
                continue
        if jobs:
            results.append((batch[0]["head_sha"], seconds(batch[0]["created_at"], max((job["completed_at"] for job in jobs), key=when))))
    spans = [span for _, span in results] if required else list(dict(sorted(results, key=lambda r: r[1])).values())
    return {
        "results": len(spans),
        **(spread(spans) if spans else {}),
        "required": sorted(required),
        "untimed": sorted(required - timed),
    }


def list_reruns(repo, runs):
    reruns = []
    for run in runs:
        if run["run_attempt"] > 1:
            first = jobs_of(repo, f"{run['id']}/attempts/1", f"list the first attempt of run {run['id']}")
            reruns.append({
                "run": run["id"],
                "workflow": run["name"],
                "attempts": run["run_attempt"],
                "conclusion": run["conclusion"],
                "failed_first": [job["name"] for job in first if job.get("conclusion") == "failure"],
            })
    return reruns


def main():
    parser = argparse.ArgumentParser(description="Time a repo's GitHub Actions runs.")
    parser.add_argument("repo")
    parser.add_argument("--rules", metavar="FILE")
    parser.add_argument("--protection", metavar="FILE")
    parser.add_argument("--setup", action="append", default=[], metavar="STEP")
    args = parser.parse_args()

    required = required_checks(args.rules, args.protection)
    runs, pr_runs, starts, workflows = [], [], [], 0
    by_workflow, limit = read_runs(args.repo)
    for found in by_workflow:
        kept = finished(found)[:limit]
        runs += kept
        workflows += bool(kept)
        found_pr = [run for run in found if run["event"] in PR_EVENTS]
        if found_pr:
            pr_runs += found_pr
            starts.append(read_since(found, kept, limit))
    no_result = {run["head_sha"] for run in pr_runs if run["conclusion"] in CUT_SHORT or run["run_attempt"] > 1}
    since = max(filter(None, starts), key=when, default=None)
    if since and not required:
        no_result |= {run["head_sha"] for run in pr_runs if when(run["created_at"]) < when(since)}
    jobs_by_run = dict(zip(
        [run["id"] for run in runs],
        side_by_side(lambda run: jobs_of(args.repo, run["id"], f"list the jobs of run {run['id']}"), runs),
    ))
    dates = sorted(run["created_at"][:10] for run in runs)
    print(json.dumps({
        "repo": args.repo,
        "per_workflow": limit,
        "workflows": workflows,
        "runs": len(runs),
        "from": dates[0] if dates else None,
        "to": dates[-1] if dates else None,
        "pr_result": time_pr_results(runs, jobs_by_run, required, no_result),
        "jobs": time_jobs(runs, jobs_by_run, set(args.setup)),
        "reruns": list_reruns(args.repo, runs),
    }, indent=2))


if __name__ == "__main__":
    main()
