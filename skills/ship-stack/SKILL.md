---
name: ship-stack
description: "Run a set of GitHub issues of one repo (a list, an epic, or a rule such as assigned to me) from one T3 Code thread into one stack of PRs, each ready to merge, merging none. Each ticket's /ship thread builds at once and takes its place on the stack when its proof is done; the orchestrator judges each new issue in or out, runs one catch-up pass at the end, and reports how to merge the stack. Also takes /ship-stack check, /ship-stack resume, finish, and the commands of a live run. Use when the user types /ship-stack with issues, an epic, or a rule."
disable-model-invocation: true
---

Paths in this skill are relative to its real folder: the one that holds this `SKILL.md`, after links are followed, as `realpath` prints it. Before you run or read one of them, put that real folder's absolute path in front of it.

Read `../../core/orchestrator/run.md` whole and follow it, with `ship-stack` as `<set-skill>`. It holds the steps every set skill shares; the sections below are this skill's own.

The Run ends as one Stack: one line of PRs, each on the PR below it, the bottom one on the base branch. Each ticket is a Layer. A ticket's `/ship` thread builds at once, and asks the script for its Place when its build, tests, and proof are done: first built, first in. The script hands out each Place in one locked step that pushes the branch, links the PRs into GitHub's stack, names a repair's PR, and moves the Layers in the Catch-up pass. Every `orchestrate.sh` below is `../../core/orchestrator/orchestrate.sh`, called as run.md says.

## Never

The orchestrator starts threads, judges new issues, and runs the Catch-up pass. It builds nothing and merges nothing: the merge is the user's, of the whole Stack at once. Each thread it starts is the user's from its first turn, as in run.md, but for a thread with a fallback whose first turn fails at once, which it archives and starts again on that fallback, per `../../core/launch/launch-t3.md` step 4, and gets one kind of message: the watcher's `$ready-pr --here <url> --leave-above`, for a Layer that clashes or whose last run is red. Its GitHub writes are the script's: the Place push, the Catch-up moves, the stack link, and the repair comment; and run.md's labels for answered Proposals, and the epic close of § Finish.

## Start

Before run.md § Start, read the user's words for these:

- `--merge` or `merge`: say `A ship-stack Run merges nothing; say --ready or --review.` and stop.
- `devin` or `cursor`: say `Cloud builds are left out: each ticket builds locally.` and go on without the word.
- `--review` or `review`: after § Start step 3, `orchestrate.sh change <owner/repo> --thread <lead> ship review all`. With no word, each thread starts in ship mode `ready`.

The start line's `left_out` gets one line per item, after the start, as `<label> out · <why>`: an issue in another repo, or one with an open PR, is no Layer.

## Judge

A check line's `judge` not empty: the new issues, a sub-issue of a Set issue or a follow-up a Layer's PR lists, wait for your judgment. None joins by itself. For each item, one test: does the Stack need it to be right?

- **In**: a piece of the asked work (`sub_of` names a Set issue), or a flaw one of this Run's Layers made (`in_diff` is `true`; `layer_pr` is the PR that made it). It is built as a new Layer on the Top, and its PR names the PR it repairs.
- **Out**: a flaw that was on the base branch before the Run (`in_diff` is `false`), or a new idea.
- **Ask**: the facts and the issue's own words do not settle it, as when `in_diff` is `null`.

Record it, then post the line it prints:

```bash
orchestrate.sh judged <owner/repo> --thread <lead> '<label>' in|out|ask "<why, a few words>"
```

An `ask` gets one question to the user in this thread, with the issue's link; their answer is `add #n` (in) or `remove #n` (out), per § Commands. A check line's `left` gets one line per item, `<label> out · <why>`.

## Catch-up

A check line's `catch_up` names the Layer the Catch-up pass has reached: it sits behind the branch below it. Move it and post the line:

```bash
orchestrate.sh catch-up <owner/repo> --thread <lead>
```

`MOVED <url> <old>..<new>`: its last check runs, and a later check moves the pass on. `CLASH <url>: <files>`: the next watcher check sends `$ready-pr --here <url> --leave-above` to the Layer's thread, and the pass waits there. `SKIP <url>: <why>`: the move needs the user; post it, and say what to do from its reason. Then run § Check again.

## Done

A check printed `"done": true`: every Layer is ready to merge, and none is behind.

1. Keep this thread at the top of the user's list, per run.md § Snooze: unsnooze it, and never settle it. The watcher ends by itself.
2. Post the report from the line's `stack`, Layers bottom first:

   ```
   Stack, bottom first:
   1. <label> <title> · <pr>[ · repairs <repairs>]
   Left out: <label> · <why>, ...      (or: Left out: none)
   GitHub stack: #<link.number>        (or: GitHub stack: not linked · <link.why>)
   Merge: <how>
   ```

   `<how>`: with a GitHub stack, merge the top PR on GitHub, which merges the Stack in one go. Without one, `gh pr merge` each PR bottom up, the bottom one first. Then say `finish` here.

## Finish

`finish`, said after the user merged the Stack:

1. `orchestrate.sh finish <owner/repo> --thread <lead>`. Post its lines as they are. Only `open <url>` lines: the Stack is not merged yet, nothing changed; stop.
2. Else its lines are close-epics' and sync's, as ship-set § Done steps 3 and 4 say. From each folder in the done line's `paths`, run `bash ../clean-worktrees/scripts/prune-worktrees.sh` and post its lines as they are.

## Commands

run.md § Commands, with two of this skill's own:

- `remove #n` of a ticket that has its Place prints `<label> has its Place in the Stack; it stays`, and changes nothing: a Layer above rests on it. Post the line.
- `ship merge #n` or `ship merge all` stops with `a ship-stack Run merges nothing; say ship ready or ship review`. Post the line.
