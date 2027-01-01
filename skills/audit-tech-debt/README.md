# audit-tech-debt

Finds what teaches agents bad habits in a repo: bad comments, unused code, copies, and hacks. It shows them on a report page, and after your go it files tickets, with the comment edits and rules in a docs ticket. It changes no file in the repo.

## Use it when

Agents in your repo keep copying hacks, calling dead code, and trusting stale comments. A `// temp fix, clean up later` tells the next agent that hacks are fine there, and an unused `formatV1` looks like the way to format a date. Type `/audit-tech-debt` (`$audit-tech-debt` in Codex) to read the whole repo, or add a folder to read less: `/audit-tech-debt src/billing`. It leaves out vendored, generated, and gitignored files.

In T3 Code, typing it moves the chat to the model of this job's tier, [tier 4](../../core/subagents/model-tiers.md), and starts there with no word from you. The chat stays on that model when the job ends. Add `--here`, as in `/audit-tech-debt --here`, to keep the chat's model.

## What you get

A report page in your browser. Its first line says what "new" means for this run, such as "since the last audit-tech-debt run, 2026-11-01". Then one sentence sums it up: "I found 7 things. I would fix 4. 2 need your choice. 1 is Known: an open ticket covers it."

The page has a section per kind. In Comments, each row is one kind of bad comment with every place it shows: comments that repeat the code, comments that are no longer true, code inside a comment, banner lines, and long notes of why. Unused code is a function, file, folder, flag, or option that nothing uses. Its row says where the agent searched: the code, text strings, scripts, and config. When a caller outside the repo might use it, as a published package's export, the row is marked Inferred and asks you. Copies are the same code in more than one place. A script finds lines repeated across the whole repo, and a helper keeps the real copies. Hacks are code that goes around a problem instead of solving it, with or without a comment: a check turned off, an `as any` cast, a `sleep` that hides a timing problem, a `catch` that drops the error, a guard that hides a bug, or a `TODO`. Before it advises on a hack, it reads the line's history: the commits, the PR, and the issue behind it. A row shows the advice (fix, keep and mark, or not a bad example), a reason, and a count. Click a row to see each place and how the agent knows, marked Seen or Inferred. Rows with new places come first, under Still spreading. A row that needs your choice stands out, and buttons filter the rows by advice. A row an open ticket already covers shows as Known and gets no question. A row whose ticket was closed but whose problem is back shows as Came back.

Some comments always stay: a short comment that says why, a license header, a doc comment on a public function, a tool line with a reason, a shebang, a pragma, and the `Given`, `When`, and `Then` lines in a test. A long note of why still gets a row, to cut it to a line or two. A hack gets one too, unless its comment says why it stays for good and that reason still holds in the code.

Then it asks only about the rows that need you, one question at a time, through [grill](../grill/). Rows with a clear answer get no question. A hack whose fix is unclear is settled there, or you drop it. When two or more rows are left, a second model checks your answers for gaps and for facts the code contradicts, and asks you about each one it finds. Then it prints one change list in chat: the tickets, and the docs ticket with the new rules, the lint settings, and the comment edits. Rows of one type that change the same files share a ticket, such as two unused helpers in one file, and a row that shares no file with another gets a ticket of its own. Say `go`, or name a line to change, such as `split R7 out of Ticket 1`.

After the go it files the tickets first. A fix to unused code, a copy, or a hack becomes a ticket, since the skill changes no code. Two or more go under one parent epic through [file-epic](../file-epic/), which shows its breakdown for one more go; one goes alone through [file-issue](../file-issue/). Everything else goes in one docs ticket, filed with the rest: each comment edit, as its file, line, and new text, with a long note of why cut to one or two lines that keep the reason; a comment for each hack you keep, with a ticket link when a fix will come, or one or two lines on why it stays for good; and each rule for `CODING_STANDARDS.md`. Its last check is that `git diff` on the code files shows only comment lines. Once every ticket exists, the skill puts the ticket numbers into the docs ticket's links. It changes no file in the repo. The one write is a line in the Run table at `~/.agents/artifacts/codebase/runs-<owner>-<repo>.md`, outside the repo, so the next run knows what is new. It writes no ADR. [ship](../ship/) builds each ticket, the docs ticket too.

When it finds nothing, the page says so, and the skill asks nothing and files nothing. Stop the grill before the go and it files nothing. Without GitHub, you still get the report, the talk, and the change list in chat, and the run ends there. A ticket it cannot file, as with a login that may not file issues, stops the run. Say `continue` and it files the rest.

## Needs

- `gh`, signed in, for the tickets and the Known check. Without it the run stops at the change list.
- A browser (`open` on macOS, `xdg-open` on Linux), with `python3`, `curl`, and `lsof` for the local server. `python3` also runs `scripts/copies.py`, which finds repeated lines. Without a browser, the `to-artifact` skill (not in this repo) publishes the page instead.
- An agent that can start subagents, for the helpers, one per kind, each reading about ten files at a time: comment-judge, unused-judge, copy-judge, and hack-judge.
- The core: [clean-codebase](../../core/clean-codebase/) scans and builds the page, [health-flow.md](../../core/clean-codebase/health-flow.md) runs the grill, the gap check, the change list, and the filing, [trail.py](../../core/history/trail.py) reads a hack's history, the same script [explain-why](../explain-why/) runs, and [facts.md](../../core/subagents/facts.md) says how facts are fetched.
- [grill](../grill/) for the talk, and [file-epic](../file-epic/) and [file-issue](../file-issue/) for the tickets.

## Fits with

- Calls [grill](../grill/), [file-epic](../file-epic/), and [file-issue](../file-issue/). A rule goes in through the Standard's shared step, as in [audit-coding-standards](../audit-coding-standards/).
- [ship](../ship/) can fix a ticket it filed later: `/ship #42`.
- Two ways to do one job go to [audit-coding-standards](../audit-coding-standards/); the same code twice stays here.
- A wait or a retry in a test goes to [audit-coding-standards](../audit-coding-standards/), and one in a CI workflow to [audit-ci](../audit-ci/).
- Shares its history script with [explain-why](../explain-why/).
- A module that only passes calls on goes to [audit-architecture](../audit-architecture/).
