---
name: ship-set
description: "Run a set of GitHub issues (a list, an epic, or a rule such as assigned to me) to closed from one T3 Code thread: a background watcher checks every few minutes and wakes the thread only when it must act, and it starts one new thread for each free issue at a new stage, with /grill, /triage, /ship, /ready-pr, or /complete-task. The user handles each thread; the orchestrator settles a finished /grill or /triage thread whose issue moved on, and closes each done epic of the run at the end. Also takes /ship-set check, /ship-set resume, and the commands of a live run. Use when the user types /ship-set with issues, an epic, or a rule."
disable-model-invocation: true
---

Paths in this skill are relative to its real folder: the one that holds this `SKILL.md`, after links are followed, as `realpath` prints it. Before you run or read one of them, put that real folder's absolute path in front of it.

Read `../../core/orchestrator/run.md` whole and follow it, with `ship-set` as `<set-skill>`. It holds the steps every set skill shares; the sections below are this skill's own.

## Never

run.md § Never. The watcher's message is `$ready-pr --here <pr-url>`, to a thread whose PR has conflicts (ADR 0015).

## Done

A check printed `"done": true`. The watcher ends by itself, and run.md § Snooze keeps this thread in view.

1. Post one summary, one line per item of `summary`:

   ```
   <label> <title> · <stages joined by →> · PR #<n> <state> · threads <links>
   ```

2. run.md § Close.
