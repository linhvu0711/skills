# triage

Finds the root cause of a bug, or the hot spot behind something slow, then files the fix ticket: at once when you name an issue, or when you say `file` after you described it in words. It does not change any code.

## Use it when

Something is broken or slow, and you don't know why yet. Type `/triage` with what you see, as in `/triage the CSV export shows dates as big numbers`. You can also name an issue, as in `/triage #42` or its URL; it reads the issue and its comments. It needs the symptom and nothing else; "something is off" gets one question back.

In T3 Code, typing it moves the chat to the model of this job's tier, [tier 3](../../core/subagents/model-tiers.md), and starts there with no word from you. The chat stays on that model when the job ends. Add `--here`, as in `/triage --here #42`, to keep the chat's model.

## What you get

A short report in chat that a worker can pick up cold:

```
Expected: createdAt as an ISO date
Actual: createdAt as epoch milliseconds
Repro: pnpm test export
Cause: src/orders/export.ts:57, writes the raw createdAt and skips formatDate, unlike line 49
Category: Our code
Evidence: the export test with an ISO assertion fails on that field
Also at: src/orders/invoice.ts:31, writes the raw createdAt too
Missed by: no test runs export with a date field; export.test.ts checks ids only
```

Once the cause is confirmed, it searches for the same mistake elsewhere: the `Also at:` line names each place, or says `none found` with the search it ran, and the ticket carries the same places as links to the lines, so they still point at the right code after later changes. A `Missed by:` line names the check that should have caught the bug before merge, such as a test, a lint rule, a review rule, or a walk, and the ticket's Done when adds that check, so the same kind of bug is caught next time. A test is the exception: the plan picks the tests, so the ticket names none. For a slow thing the cause line is a hot spot with its share of the time, like `900 of 1200 ms`. The baseline passes the one-side checks of the shared [benchmark checklist](../../core/perf/benchmark.md): repeat runs with the median and spread, the limit named, the physical limit, and the share of the path. Old and new in turns, and both sides tuned, come in when it compares the number with the hot spot stubbed. The report then carries `Baseline:` and `Target:` lines. The fix takes the first rung of the fix order that reaches the target: don't do it, don't repeat it, do less, do it later, do it in parallel, do it cheaper. It does not stop at a place, like "somewhere in this process": the cause is the line where the mistake is made, and it proves it by turning the bug off and on again. A check that costs money or time, like a rented Sandbox, it runs after one line about the cost, with no question. Triage picks the fix itself and writes each choice with its reason under `Decided` in the ticket, along with any `## Docs to write` entry it needs. It runs a grill only on choices that are yours: options with a visible difference that code, docs, or past decisions do not settle, choices that affect access or risk data loss, or choices that are hard to undo. Two fixes of different size are not enough on their own, and perf fixes follow the same three tests (the target is still yours). When a grill runs, it gets only the choices that pass those tests.

Then comes the ticket, through [file-issue](../file-issue/). If you described the problem in words, the report ends with ``Reply `file` for a ticket.``, and it opens no issue until you say `file`. That holds for a thread [run-in-t3](../run-in-t3/) started too. A grill comes before that line, so the ticket holds what you settled. If you named an issue, it files at once, with no question. The ticket follows the bug's category: a `fix` for our code, a `perf` for a hot spot, a `chore` for a missing guard or a pinned dependency, a `docs` for a missing setup step, or nothing when no code work is left. It never files a `spike`: it keeps checking in the same session until it finds the cause. When it needs a thing only you have, like a log or the steps you took, it asks you for it and files nothing. If you started from an issue, it adds what it found to that issue as a comment. The part that is yours (an ops fix, a data fix, a local command) stays in the report. You do not run `/file-issue`. When you started from an issue, as in `/triage #42`, that issue becomes the ticket: new title, new body, same number, and the old text kept under "Original report". Nothing new is opened and nothing is closed.

The repo is left as it found it, and your machine is yours to change: a local fix comes back as a command on the clipboard.

A `perf` ticket's body now carries a `Baseline:` line (the number, its median, spread, run count, command, and machine) and a `Target:` line, so the number reaches the plan and the PR.

## Needs

- `git`, for the log and for `git bisect`.
- `gh`, signed in, to read the issue you name and to file the ticket.
- Sub-agents: explorers and runners, per the reader and runner jobs in `../../core/subagents/facts.md`, for repro loops and bisects, started as the harness table, `../../core/subagents/harness.md`, says for your harness.
- A clipboard tool, optional, for the fix command on a local-env bug, through [copy.sh](../../core/copy.sh): macOS, Linux, or Windows. With none, it says the copy was skipped.
- [benchmark.md](../../core/perf/benchmark.md) from the core: the checks a speed number must pass.
- [grill](../grill/), when a fix choice is yours.
- [file-issue](../file-issue/), to file the ticket.

## Fits with

- Calls [grill](../grill/) when a fix choice is yours.
- Calls [file-issue](../file-issue/) to file the ticket when you say `file`, or to rewrite the bug issue into it at once.
- Starts [read-source](../read-source/) when a library's docs leave open what its code does.
- Started by [run-in-t3](../run-in-t3/), from a bug issue or from plain text.
- Suggested by [grill](../grill/) for bugs and slow things, and by [file-issue](../file-issue/), [file-epic](../file-epic/), and [make-plan](../make-plan/) when a `fix` ticket has no known cause.

## Credits

Adapted from the `diagnosing-bugs` skill in [mattpocock/skills](https://github.com/mattpocock/skills) (MIT). The structure and some sentences come from there, rewritten around this repo's skills.

The perf baseline checks, the fix order, and the search for the same mistake elsewhere take ideas from the `benchmark-checklist` skill and `poteto-mode/playbooks/perf-issue.md` in [pstack](https://github.com/cursor/plugins/tree/main/pstack) by Lauren Tan (MIT). No text was copied.
