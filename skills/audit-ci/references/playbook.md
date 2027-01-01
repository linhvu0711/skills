# CI playbook

What a CI audit looks for and how each fix is judged. A **find** is one thing that makes CI slow, lets it lie, or leaves it unsafe, with its numbers and its proof.

## Rules

Every fix the report proposes keeps these three. A fix that breaks one is no fix; a CI that breaks one today is a find.

1. **Full suite before main.** Every test runs before code reaches the default branch. Test selection only narrows the feedback on a PR.
2. **A failure stays red.** A check that needs a retry has a bug; the fix finds it. Retries, wider timeouts, and skipped tests are finds, never fixes.
3. **Checks only stay or grow.** Lint rules and required checks are kept or added. A tool swap lists, before the switch, every case the old tool caught that the new one misses.

## Targets and time limits

A **run part** is a job's waiting, setup, or work time. A **target** is the time a run part, or the whole PR result, should reach after the fix. Propose it from the measured p50 and p95 and the stack, with the reason in one line, as `setup 1m50s → 20s: the packages come from a cache`. Pick what the stack can reach on this repo; a native build or a large test suite gets a target it can meet.

The **aim** is a PR result 4x shorter than today's p50, as `6m16s → 1m34s`. It covers the whole PR result, never a single fix: each fix keeps its own measured target so its issue can close. The aim never bends the three rules above. There is no aim when the PR result p50 is already under 1m, or when the repo has no past PR runs to measure (the first-CI path too); the report says which.

A **time limit** is the run time past which a job fails. Every job gets one, from its own runs: just above its slowest normal run, as `tests: p95 38s, slowest 44s, limit 1m`. It goes in the job as `timeout-minutes`, which takes whole minutes, so round up. The limit catches a real break, such as a lost cache, while a busy machine still passes.

## Find kinds

Look for every kind below. A kind becomes a find only when this repo's own files, runs, and PRs show the problem, so a small repo with one short job gets a short report. Each find names its goal, its `path:line` or its numbers, and its size.

### Speed

- **Waiting**: a job's wait p95 over 30s, or jobs queued behind each other.
- **Setup**: the biggest setup steps: an install with no cache, a cache that misses on PRs because main never saves it, a full clone where `filter: blob:none` or a shallow fetch would do, a toolchain that installs on every run.
- **Costly cache**: a cache whose saves take more time than its hits win back. The proof is in the logs of the runs that used it, at least three hits and three misses: a hit wins the install time of a miss, less the restore and install time of the hit; a miss costs its save time. It is a find when, over the runs read, the hits won fewer seconds than the saves took: drop the cache, or save it from one job on main alone.
- **PR-only caches**: a cache saved on a PR's branch, which only that PR can read, while the repo's caches together hold 8 GB or more. GitHub's default limit is 10 GB, and past it the oldest caches go, main's too. The fix: PRs restore, and only main saves.
- **Slowest job**: the job that ends the PR result. Check how many cores its `runs-on` gives it. Split it, or give its tests more cores before more shards: match workers to cores, split a test file over 20s, balance shards from recorded file times, and give each shard its own throwaway database.
- **Machine**: a find when both hold: the job that ends the PR result is short of CPU or waits over 30s for a machine, and the free fixes together miss the aim. Check what faster runners this repo's owner (`isInOrganization`, `visibility`) can use and their current prices on the web at run time. Name the job's `runs-on` and its cores, the machines the owner can use, their current prices, and the monthly cost at this repo's run count. When the owner can use none, this is no find; name the machine as part of what blocks the aim instead. When the web price check fails, say so in the report and give no cost. A Machine find is always big, since it costs money; any account the user must set up goes at the top of the issue, per Issues below.
- **Shape**: a required job that waits on another with no need; small checks spread over jobs that could be one job listing every failure. In the job that ends the PR result, checks that run one after another, where none writes a file another reads and the PR would end at least 10s sooner: run them at the same time in that job. It waits for each one by its process id, prints each log under its name, and fails when any of them failed.
- **Old runs**: no `concurrency` group with `cancel-in-progress`, so a new push leaves the old run going.
- **Skip list**: PRs that run a job they cannot affect. Build the skip list per repo from which checks read which files: a README that a repo check reads keeps that check. Two cases:
  - **No check reads the files**, such as docs: the PR skips the checks, with no full run later.
  - **A whole job reads none of them**, in a repo with several parts, such as a server job on a PR that changes only the web app. The merged PRs show how often. A part another part uses counts as read. A test can read a file nobody listed, so rule 1 holds as under Test selection: everything runs once before the merge.

  A changed file the list does not name runs every job, and so does a failure to read the diff. The skip goes inside the job, as a first step or a job `if:`, so a required check still reports. A workflow-level `paths` filter leaves a required check waiting forever, and so does an `if:` on a required matrix job: skipped, it reports one check under its unfilled name, as `test (${{ matrix.shard }})`. A matrix job that can skip needs a merge check.
- **Test selection**: on a PR, run only the tests the diff can reach, and list the inputs that rerun everything (a lockfile, a shared config). Rule 1 holds by what the repo can use. GitHub gives a merge queue to an org repo that is public, or private on Enterprise Cloud or Enterprise Server: there the queue runs the full suite. Any other repo: a draft PR runs the selected tests and a PR marked ready runs the full suite as a required check, with the branch up to date with main. A private org repo: propose the queue only when the user says the org has Enterprise Cloud or Enterprise Server; the grill asks.

### Honesty

- `continue-on-error: true`, `|| true`, `set +e` around a check, or a step that swallows its exit code.
- Retries: a retry action, a test runner's retry flag in a workflow step, a wider timeout added to a job after a failure. A `sleep` or a retry in a test file is audit-coding-standards' find, by the test rules.
- Skipped tests: a test filter in a CI file, as `-k 'not slow'` or `--testPathIgnorePatterns` in a workflow step. A `.skip`, `xit`, or `@skip` in a test file is audit-coding-standards' find, by the test rules.
- A required check that no job reports, or a job no rule requires. A job the merge check waits for counts as required.
- **Merge check**: one job that needs every other PR job in its workflow file, and that the branch requires in their place, so jobs can split, skip, or change names with no change to the rules. `needs` reaches no job in another file, so each file with PR jobs keeps its own required check. Look for it only when the branch requires checks and a PR job is a matrix or can skip. None there: propose one. One there: it runs with `if: always()`, since GitHub counts a skipped required job as passed; its `needs` lists every other PR job in its workflow file; and it passes a skipped job only when the skip list said to skip it. A part that is missing is a find.
- **Flaky runs**: each re-run from the timing script whose `conclusion` is `success`, with the job that failed first. A re-run that failed again is a real failure, not a flaky run. Two or more flaky runs on one job is a big find.
- **Change detectors**: tests whose fixes in merged PRs changed only the test, never the code, such as a snapshot rewritten on every menu change. Tests of login, privacy, data migrations, or parallel work stay, whatever their history.

### Security

- An outside action pinned to a tag or a branch, as `@v4`, where a commit SHA would fix the code it runs.
- No `permissions` block, or one broader than the job needs, as `contents: write` on a job that only reads.

### Other

- **Broken workflow files**: a job that can never run, a `needs` on a missing job, an expression that never matches.
- **Work done twice**: two jobs that each install or build the same thing, where one job builds it and the others take its output.
- **Local hooks**: a pre-push hook that runs the same checks as CI, so a red shows before the push. A hook beats a line in `AGENTS.md`, since an agent skips a step it only reads.

## Issues

Each issue's Done when holds:

- the target, measured on at least 10 real runs after the change, as `setup p50 under 20s on 10 PR runs`;
- the time limit set on each job it touches;
- for a tool swap, the old and new tools run side by side first, and the issue lists what the new one misses;
- for test selection, a real change hidden from it on purpose turns CI red;
- at the top, any account, secret, or setting only the user can give. For a merge check that is the branch rule: once the job has run on main, require it and drop the checks it covers.
