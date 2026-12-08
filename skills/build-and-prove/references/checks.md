# Checks of a plan with no UI

The Gates and the perf measure of a plan with `UI: none` (ADR 0079). SKILL.md step 8 reads this file for such a plan, on a first build and on a follow-up (SKILL.md § Follow-up). Paths start at the skill folder. `WT`, `BASE`, `PERF`, and `PROOF` are the ones SKILL.md holds.

## Where each Gate runs

As in a plan with walks: step 8's `gates --ci` call leaves each Gate the PR's CI runs to CI and runs the rest in the run's Sandbox, each line ending `(sandbox)`. A Gate the Sandbox cannot run goes to the local machine with `--on-local`, as step 8 says; no other Gate runs there.

The Sandbox starts only when a Gate is left for it. Run step 8's call first. When CI runs every Gate, the call needs no Sandbox and no proofbox, and writes each line as `not run: CI runs it (<workflow file>)`. When a Gate is left, it stops with `no Sandbox for <PROOF>; run box.sh up first`, or `proofbox is not installed`. Then run steps 2, 4, and 6 of SKILL.md, in that order, with their stop points, and the call again. A Sandbox that will not start ends the run as step 6 says, as in a plan with walks; the commits stay, and a run again picks up at step 8. Step 11 deletes the Sandbox.

## Perf

With a `PERF` block, after the Gates, with no other Gate running. Measure per `../../core/perf/benchmark.md`. Put the base in a second worktree, from `origin/<BASE>` fetched just before; hold its `BASE_TREE`:

```bash
bash ../../core/git/base-tree.sh "$WT" <BASE>
```

Run the block's `Command` in turns, `cd <BASE_TREE> && <Command>` then `cd "$WT" && <Command>`, as many times each as the `Pass rule` says. Write one line to `checks.txt`: `<Command> · <short SHA> ·
<metric>: <base median> → <head median> <unit>, median of <n> in
turns, spread <low> to <high> (local machine)`. A base median outside the `Before` spread adds ` (issue Baseline: <Before>)` before `(local machine)`, per `../../core/github/pr-shape.md` § Proof. Then `bash ../../core/git/base-tree.sh --remove <BASE_TREE>`.

## Red

A red Gate, or a perf line whose head misses the `Pass rule`, is the builder's: a follow-up per `render.sh local prompt` § Follow-up, `# Check` naming the Gate and its output file, so the builder reads the output and does not run the Gate again. Then run the checks again, from § Where each Gate runs.

Every Gate that ran is green, and every other line is `not run`: the checks are done.
