---
name: ship-set
description: "Run a set of GitHub issues (a list, an epic, or a rule such as assigned to me) to closed from one T3 Code thread: a background watcher checks every few minutes and wakes the thread only when it must act, and it starts one new thread for each free issue at a new stage, with /grill, /triage, /ship, /ready-pr, or /complete-task. The user handles each thread; the orchestrator settles a finished /grill or /triage thread whose issue moved on, and closes each done epic of the run at the end. Also takes /ship-set check, /ship-set resume, and the commands of a live run. Use when the user types /ship-set with issues, an epic, or a rule."
disable-model-invocation: true
---

Paths in this skill are relative to its real folder: the one that holds this `SKILL.md`, after links are followed, as `realpath` prints it. Before you run or read one of them, put that real folder's absolute path in front of it.

Read `../../core/orchestrator/run.md` whole and follow it, with `ship-set` as `<set-skill>`. It holds the steps every set skill shares; the sections below are this skill's own.

## Never

The orchestrator starts threads, and does two things in a thread it started: the script's watcher sends `/ready-pr <pr-url>` when that thread's PR has conflicts, and you settle a finished /grill or /triage thread per `../../core/orchestrator/run.md` § Settle (ADR 0013, ADR 0015, ADR 0024). Each thread it starts is the user's from its first turn: leave it to them. So the orchestrator starts a thread once, and once more, on Opus, when a Neon thread's first turn fails at once, per `../../core/launch/launch-t3.md` step 4; a thread that failed or ended with no new stage waits for the user's `restart #n`. It writes nothing to GitHub: no comment, no close, no merge, and only the labels below. Three exceptions: `resume #n` takes the `waiting` label off a task, as run.md § Commands says, since the user asked for it; and § Done closes each epic of the run that is still open, since its sub-issues are all closed (ADR 0039), and an answer to a Proposal is written to the issue as its label, made first when the repo lacks it, per run.md § Commands (ADR 0013).

## Done

A check printed `"done": true`.

1. Keep this thread at the top of the user's list, per run.md § Snooze: unsnooze it, and never settle it. The watcher ends by itself, since the run is done.
2. Post one summary, one line per item of `summary`:

   ```
   <label> <title> · <stages joined by →> · PR #<n> <state> · threads <links>
   ```

3. `../../core/orchestrator/orchestrate.sh close-epics <owner/repo> --thread <lead>`, and post its lines as they are, one per epic of the run that was still open. Each closes that epic on GitHub as completed, since the done rule waited for every sub-issue. A `not closed` line leaves that epic open; go on.
4. `../../core/orchestrator/orchestrate.sh sync <owner/repo> --thread <lead>`, and post its lines as they are, one per repo the run worked in. Each fast-forwards the default branch of that repo's main checkout to origin's, so clean-worktrees judges by the merged work. A `not updated` line leaves the branch as it was; go on.
5. From each folder in the check line's `paths` (the main checkouts), run `bash ../clean-worktrees/scripts/prune-worktrees.sh` and post its lines as they are, as `/ship` does after its merges.
