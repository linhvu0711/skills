# make-pr

Opens a pull request for the work in your checkout, or updates the one already open, in the same shape as every PR these skills make.

## Use it when

You made a change by hand in a chat and want it up for review: "make a PR", "open a PR", or `/make-pr` (`$make-pr` in Codex). The agent also picks it up on its own from those words. For work that starts from an issue and should go all the way to ready-to-merge or merged, use [ship](../ship/).

## What you get

From a dirty tree to an open PR in one run. It makes a branch when you are on `main`, commits each change with a Conventional Commits message, runs the repo's own checks, pushes, and opens the PR ready for review. For any work you made by hand, it first rereads the new tests and removes any that would only fail when another one does. The branch and the body follow the shared [PR shape](../../core/github/pr-shape.md). The title takes the repo's own shape first: its written title rule, else the shape most of its recent merged PRs share, bots left out. A repo with neither gets `type(scope): summary`. [titles.md](../../core/github/titles.md) holds that order, and `title_facts.py` reads the facts from GitHub each time. The PR gets no size label; the report gives its size, the count of its changed lines from the shared script. When a repo's own workflow labels PRs by size, make-pr reports the size that workflow gave. The title names what the change gets a user or a caller, not how it works inside. Before it opens the PR, it runs [unslop](../unslop/) on the prose of the title and body; code, commands, paths, links, and the `Demo` and `Proof` parts stay as written. The body: `Closes #N` when an issue exists, `Summary` (the problem first, then the fix), `Demo` (the screenshots, then the videos, when the work has them), `Where to look` (it opens with a `Risk` line: can a revert undo the change, and what breaks if it is wrong), `Breaking changes` when something else must happen, `Proof`, and `Follow-ups`. A repo with its own PR template keeps that template's headings. Given a proof folder from [build-and-prove](../build-and-prove/), its `Demo` part carries the screenshots and playable videos, a video filmed before HEAD marked with its commit, uploaded with `gh pr edit --attach`. Each test in `Proof` links to its lines at the head commit, not the branch, so a later push or rebase never moves a link onto the wrong test; each run of make-pr links at the new head. Every PR command names the repo with `-R`, so the upload works from the proof folder, which is not a git checkout. The checks its `checks.txt` lists for HEAD count as run, in the Sandbox or on the local machine as each line says, so none runs again; a `not run` check is left to CI, and when the shared `ci-covers.sh` finds no GitHub workflow that runs its exact command on pull requests, make-pr stops and asks. When the branch already has an open PR, it uses that PR's base, pushes, and writes the title and body again for the whole branch, keeping the `Follow-ups` lines. Before it opens the PR, it reads the title, the body, and each screenshot and video for a secret or a private detail, such as a home path or an email address: it takes one out of the text, and it stops on one in a screenshot or a video. It stops when files that are not part of this work are in the tree, when a check is red, and when the push is rejected. The last message:

```
PR: feat(export): write ISO dates (#61) · size S · checks: 2 green
https://github.com/acme/shop/pull/61
Next: /ready-pr
```

It never merges.

A `perf` ticket's body now carries a `Baseline:` line (the number, its median, spread, run count, command, and machine) and a `Target:` line, so the number reaches the plan and the PR.

A `perf` PR proves its speed line with one Proof row: the metric and unit, `before → after`, the run count, and the command, plus the issue's Baseline when the base median falls outside its spread.

## Needs

- `gh`, signed in, and `git`. With a proof folder, `gh` 2.99 or newer, and `ffmpeg`, to read a video's frames for the leak check.
- [unslop](../unslop/), for the prose of the title and body.
- From the core: [pr-shape.md](../../core/github/pr-shape.md), [repo-rules.md](../../core/coding-standards/repo-rules.md) for the repo rules that come before it, [test-rules.md](../../core/coding-standards/test-rules.md) for the new tests of any work, [size.md](../../core/sizing/size.md) and its count script [size.py](../../core/sizing/size.py), and [issue-rules.md](../../core/github/issue-rules.md) for a repo's own size workflow.
- `python3`, for the count script.

## Fits with

- Hands off to [ready-pr](../ready-pr/), which takes the open PR to ready-to-merge.
- Called by [grill](../grill/) for its docs PR at the close-out, and by [ship](../ship/) after [build-and-prove](../build-and-prove/), with its proof folder.
- Named by [audit-coding-standards](../audit-coding-standards/) as the next step.
- Shares the PR shape with [build-in-cloud](../build-in-cloud/), whose cloud builders open their own PRs.
