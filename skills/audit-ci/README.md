# audit-ci

Times a repo's GitHub Actions runs and reads its merged PRs and workflow files, then shows what makes CI slow, what hides a failure, and what leaves it unsafe. It grills you on the choices in its finds and files the fixes: one issue, or an epic for two or more.

## Use it when

CI takes long enough that you wait on it, a check turns green after a re-run with no change, or you have never looked at what your workflows do. Type `/audit-ci` in the repo. It works on GitHub Actions only; on any other CI it says so and stops. On a repo with no CI yet, it proposes a first one.

In T3 Code, typing it moves the chat to the model of this job's tier, [tier 4](../../core/subagents/model-tiers.md), and starts there with no word from you. The chat stays on that model when the job ends. Add `--here`, as in `/audit-ci --here`, to keep the chat's model.

## What you get

An HTML report that opens in your browser as a local page. The top says how long a PR waits for its CI, up to the last check it needs to merge, or up to the last job when the repo requires none. It also sets an aim 4x shorter than that p50, shows three times (now, aim, and what the fixes together should reach), and explains what blocks the rest on any miss. A repo already under 1m or with no past PR runs has no aim, and the report says so. Cancelled runs, runs that have not ended or wait for approval, and re-runs stay out of that time. A required check that another app reports is named as not timed.

Under it is a timing table built from up to 50 finished runs of each workflow, out of its newest 100, or more of each when that gives fewer than 150 in all: for each job, how long it waits for a machine, how long setup takes (clone, install, caches), how long the checks take, and the slowest run. A script does the math, so a p95 is always a real run's time.

Each big find gets a card: the change, its goal (speed, honesty, or security), the file and line, the time now and the target, the time limit for each job it touches, and the proof. Small ones, such as an action pinned to a tag where a commit would be safer, sit in short tables. The report ends with a top pick.

What it looks for:

- **Speed.** Machine waits, setup with no cache, the job that ends the PR result, jobs that wait on each other with no need, old runs that keep going after a new push, PRs that change only docs and still run every check, whole jobs a PR cannot affect (the server tests on a web change), and tests a PR's diff cannot reach. Also caches that take longer to save than they win back, checks in the slowest job that could run at the same time, and faster machines when free fixes miss the aim and the slowest job is short of CPU or waits over 30s. For a faster machine, it reads `runs-on` and its cores, checks which runners the repo's owner can use, and looks up current web prices and monthly cost.
- **Honesty.** Steps that hide a failure (`continue-on-error`, `|| true`, retries, a test filter in a CI file that skips tests), runs that passed only on a re-run, and tests whose fixes only ever changed the test. When jobs can skip or split, it looks for a merge check: one required job that passes only when the others passed or had a reason to skip. A `.skip` in a test file is left to audit-coding-standards.
- **Security.** Outside actions pinned to a tag, and a CI token with more access than its job needs.
- **Other.** Workflow files with a job that can never run, work two jobs do twice, and a push hook that does not run what CI runs.

The report lists a problem only when your repo's own files, runs, and PRs show it. A small project with one short job gets a short report.

On a TypeScript or JavaScript repo it also reads a file of TS/JS tool tips (bun, oxlint, the native TypeScript compiler), and each run checks those tips on the web before it proposes them. Other stacks get the web check alone.

Right after the report, a [grill](../grill/) asks about each big find. Each target and time limit is proposed from the repo's own run times, with the reason, and you accept or change it. A small find needs no question, since its fix is clear. Say `drop` to skip a find. Then a second model checks the answers once, and you see one change list, where finds of one type that change the same files share a ticket. On your `go`, it files one issue through [file-issue](../file-issue/), or an epic through [file-epic](../file-epic/) for two or more, each issue with a measured line under Done when, such as `setup p50 under 20s on 10 PR runs`. A decision record (an ADR) from the grill goes in the first issue, or in a docs issue of its own when nothing else is filed. It changes no file in the repo.

It changes no code and no workflow file. It never proposes a retry, a wider timeout, or a skipped test as a fix, and it keeps the full test suite running before anything reaches main.

## Needs

- `gh`, logged in, with read access to the repo's Actions runs, PRs, and branch rules. Without admin access it reads only the required checks of classic branch protection, and the report says so.
- `python3`, for the timing script.
- Sub-agents: explorers for the workflow files, the PR history, the caches, and the stack, per the reader job in `../../core/subagents/facts.md`, and one with the web for the tip and runner-price checks, and the gap-checker, a second model that checks the grill's answers when there are two or more finds.
- A browser (`open` on macOS, `xdg-open` on Linux), with `python3`, `curl`, and `lsof` for the local server, and the network for Tailwind. Without a browser, the `to-artifact` skill (not in this repo) publishes the page instead.
- [grill](../grill/), [file-issue](../file-issue/), and [file-epic](../file-epic/), for the finds.
- From the core: [health-flow.md](../../core/clean-codebase/health-flow.md), the steps after the report, [facts.md](../../core/subagents/facts.md), [open.md](../../core/page/open.md), which serves and opens the page, and [gh.py](../../core/github/gh.py), which runs `gh` and reads its error.

## Fits with

- Calls [grill](../grill/) on the choices in its finds, then [file-issue](../file-issue/) or [file-epic](../file-epic/) to file them. The issues it files go through [make-plan](../make-plan/) and [ship](../ship/) like any other.
- [triage](../triage/) is for one slow thing whose cause you do not know yet. This skill audits the whole CI at once.
- No other skill calls it; you start it yourself.
