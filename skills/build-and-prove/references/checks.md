# Local checks

The Gates and the perf measure of a plan with `UI: none`, which starts no Sandbox (ADR 0019). A plan with walks leaves CI's Gates to CI by the same rule, in SKILL.md step 8's `gates --ci` call (ADR 0038). SKILL.md step 8 reads this file for a plan with no UI, on a first build and on a follow-up (SKILL.md § Follow-up). Paths start at the skill folder. `WT`, `BASE`, `PERF`, and `PROOF` are the ones SKILL.md holds. The checks run on the head commit.

## Where each Gate runs

The Gates are the full suite, typecheck, lint, and build under the plan's `Facts`, every command the repo's `AGENTS.md` or `CLAUDE.md` names as a check, and every command a row of the plan's Proof table names as its proof, as `mycli status`, but not a `Perf:` command, a `none` line left out and a command named twice once. Step 10 of SKILL.md takes a Proof row's result from its line in `checks.txt`. Run them all in one call, each command in single quotes:

```bash
bash scripts/box.sh gates "$PROOF" --local "$WT" -- '<Gate>' '<Gate>'
```

It asks `../../core/github/ci-covers.sh` which Gates the PR's CI runs. Each of those runs on the PR, not here, and its line is `<command> · <short SHA> · not run: CI runs it (<workflow file>)`. It runs the other Gates one at a time, never two at once, since two suites at once overload the local machine (ADR 0011), and their lines end `(local machine)`, as in `pnpm lint · 1a2b3c4 · 0 errors (local machine)`. It writes every line of `$PROOF/checks.txt`, fresh on each call. Write no Gate line by hand. Exit 3 means a red Gate: stderr has `red: <command> · exit <code> · output <file>` for each (§ Red). Exit 1 is a stop, with `stop:` on stderr: show it, stop.

## Missing tool

A `missing tool:` line on stderr, for a tool the local machine lacks: say `<tool> is not installed on this machine; install it, then say go.` and wait. On `go`, run the `gates` call again. A Gate that cannot run here for another reason, such as one that needs Docker the machine cannot start: run the `gates` call again with it as `--not-run '<command>' '<why>'` in place of its place after `--`, and pass that option on every later call. Its line is `<command> · <short SHA> · not run: <why>`, and `/make-pr` names it for CI.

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

Every Gate here is green, and every other line is `not run`: the checks are done.
