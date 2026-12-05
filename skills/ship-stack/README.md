# ship-stack

Runs a set of issues from one T3 Code thread into one stack of PRs, each PR on the last one done. It stops with the whole stack ready to merge, and merges none of it.

## Use it when

You have several tickets in one repo that you want to review one PR at a time and merge in one go, and you work in T3 Code. Name the set as you would for [ship-set](../ship-set/):

- `/ship-stack 12 14 15`: these issues.
- `/ship-stack epic 70`: the epic's open sub-issues.
- `/ship-stack assigned to me`: your open issues, read once at the start.
- `/ship-stack --review epic 70`: each ticket waits for your `go` on its plan. With no word, each one stops at a ready PR.

The thread you type it in becomes the orchestrator, as in ship-set. A `--merge` word stops the run at once: this skill never merges.

## What you get

Every ticket that nothing blocks starts at once, each in its own `/ship` thread. When a thread's build, tests, and proof are done, it asks the run's script for its place in the stack: first built, first in. The script pushes the branch in one locked step, so two tickets that finish together get two places. The PR then opens on the PR below it. A ticket that finished on an old top moves onto the new one, runs its tests again, and asks again. A ticket blocked by another starts once its blocker has its place.

Fixes from a PR's own checks and review stay in that PR and move no PR above it, so CI and review do not run again on PRs whose diff did not change. A PR catches up early only when it clashes with the one below. A flaw a thread finds in a lower PR becomes an issue. Once the orchestrator lets it in, the run builds it as a new PR on the top, and the script comments on that PR with the PR it repairs.

Each new issue, a sub-issue or a follow-up a PR lists, gets one line in the thread and on the board: in or out, with the reason. In means the stack needs it to be right: a piece of the work you asked for, or a flaw one of the run's PRs made. Out means a flaw that was on the base branch before the run, or a new idea. The script gives the orchestrator the facts it can check. It says whether the issue is a sub-issue of one in the set, and whether the lines the issue names sit inside the stack's own diff. For a line inside, it names the PR that wrote it. When the facts do not settle it, the orchestrator asks you. Say `add #n` or `remove #n` to turn a decision over. `remove #n` stops working once that ticket has its place.

These stay out from the start, each with one line that says why: an issue in another repo, an issue that already has an open PR, and a cloud build. An issue another run holds shows as held, and a ticket it blocks waits until it closes.

From the second PR on, each check links the PRs into GitHub's stack. When GitHub refuses, the run goes on and the report says why.

When every PR's own loop is done, the orchestrator runs one catch-up pass, bottom up: the bottom PR moves onto the base branch's new tip, and each PR that is behind moves onto the one below it, with one last check run each. A clash or a red run goes to the thread that owns that PR, and the pass waits there. When every PR is ready, the watcher stops and the thread posts the report: the PRs in order, each repair and the PR it repairs, each issue left out and why, and how to merge. After you merge, say `finish` in the thread: it closes the epic, fast-forwards your local base branch, and removes the run's worktrees. Said before the merge, it lists the PRs still open and changes nothing.

The board shows the stack above the columns: the PRs bottom first with their state, the held issues, and the issues left out with the reason.

## Needs

- What [ship-set](../ship-set/) needs: a T3 Code chat, `gh` signed in, `git`, `jq`, `python3`, and a main checkout of the repo.
- The [ship](../ship/), [ready-pr](../ready-pr/), and [clean-worktrees](../clean-worktrees/) skills, and [grill](../grill/) and [triage](../triage/) for issues that need shaping first.
- GitHub's stacked PRs API on the repo, for the link. Without it, the run goes on unlinked, and you merge the PRs bottom up.

## Fits with

- Shares its run script, watcher, board, and steps with [ship-set](../ship-set/), through `../../core/orchestrator/`.
- Starts each ticket with [ship](../ship/), with the run's place command, and ship runs [ready-pr](../ready-pr/) with `--leave-above`, so the run moves the PRs above, once, at the end.
- Moves a PR in the catch-up pass the way ready-pr's restack does, with `../../core/git/move-branch.sh`.
