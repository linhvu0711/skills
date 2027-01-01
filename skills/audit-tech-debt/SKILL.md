---
name: audit-tech-debt
description: "Find what teaches agents bad habits in a repo: bad comments, unused code, copies, and hacks. Show them on a report page, talk through your choices, and after your go file tickets, with the comment edits and rules in a docs ticket, and no file in the repo changed."
disable-model-invocation: true
---

Paths in this skill are relative to its real folder: the one that holds this `SKILL.md`, after links are followed, as `realpath` prints it. Before you run or read one of them, put that real folder's absolute path in front of it.

First, before you read anything else, follow `../../core/launch/move-chat.md` with the skill `audit-tech-debt`, which can move this chat to the job's model. `--here` right after the skill's name keeps the chat's model.

Agents copy what the code shows them. A `// temp fix, clean up later` comment reads as "hacks are fine here", a stale comment reads as truth, an unused function reads as the way to do a job, and a copy or a hack invites one more. This skill finds those, and after the user's go it files a ticket for each fix, and a docs ticket with the comment edits and a rule where one stops the next. It changes no file in the repo: its docs ticket changes comment lines only, and a fix to code is a ticket.

Read `../../core/subagents/facts.md` first: you are the brain, helpers retrieve, short lookups are yours.

Then read `../../core/clean-codebase/run.md` and follow it whole. It scans and reports, then hands the rows to the health flow of `../../core/clean-codebase/health-flow.md`: grill, gap check, change list, file, and links. It asks this skill for four things: § Kinds, § Search, § Helper, and § Apply, below.

## Always stays

These comments are never a place, and no row names them:

- a short comment that says why: a reason, a limit, or a source the code cannot show, such as the reason for a magic number;
- a license header;
- a doc comment on a public function or type;
- a tool line with a reason, as `// eslint-disable-next-line no-console -- CLI output`;
- a shebang;
- a pragma;
- the `Given`, `When`, and `Then` lines in a test.

A long note of why is a Comments row. A hack is a Hacks row, unless its comment settles it (§ Kinds, Hacks).

## Kinds

Four report kinds, each with its own helper (§ Helper).

### Comments

Id `comments`, title `Comments`. Five kinds of row, each with its advice:

- **Repeats the code**: `// loop over users` above the loop. Advice `fix`: delete. All such places are one row.
- **No longer true**: `// returns null` above code that throws, or a `TODO: retry` above code that retries. Advice `fix`: delete it, or correct it when the comment says something the code cannot show; the change list gives the new text. All such places are one row.
- **Code inside a comment**: `// const old = fetchV1()`. Advice `fix`: delete. All such places are one row.
- **Banner line**: `// ===== helpers =====`. Advice `fix`: delete. All such places are one row.
- **Long note of why**: many lines that explain a decision, as a twenty-line block above a retry loop. Advice `fix`: cut it to one or two lines that keep the reason; the change list gives the new text. One row per note.

A tool line with no reason is not a row.

### Unused code

Id `unused`, title `Unused code`. A function, a file, a folder, a flag, or an option or mode that nothing uses, as an exported `formatV1` with no caller, or a `--legacy` flag that no script passes. One row per thing; a folder and its files are one row. Each place names the searches that found no caller: in the code, in text strings, in scripts, and in config, and whether a name built at run time could reach it. Advice `fix`: a ticket to delete it. When a caller can exist outside the repo, as an export of a published package, a public API route, or a command a user types, the place is `Inferred` and the row's `choice` is true: whether an outside caller still needs it is the user's.

### Copies

Id `copies`, title `Copies`. The same code in two or more places, as one date parser pasted into three modules. One row per group; each copy is a place. Advice `fix`: a ticket to keep one copy and call it from the others. `fine` when the copies must stay apart, as a script that has to run with no imports.

### Hacks

Id `hacks`, title `Hacks`. Code that goes around a problem and does not solve it, with a comment or without one. Some examples; the list is not complete:

- a line that turns a check off: `// eslint-disable-next-line`, `@ts-ignore`, `# noqa`;
- an unsafe cast: `as any`, `as unknown as User`;
- a wait that hides a timing problem: `sleep(500)` before a read;
- a `catch` that ignores the error: `catch {}`, `except: pass`;
- a guard that hides a bug: a null check for a state no correct caller reaches, per `../../core/review/general-rules.md` rule 7;
- a `TODO`, `HACK`, or `FIXME` note, as `// temp fix, Safari drops the first event` or `// don't touch, breaks prod`.

A tool line with a reason (§ Always stays) is not a hack. A hack whose comment says why it stays for good is settled while that reason holds in the code: it is not a place. The reason can also sit in an ADR the comment links. A reason that stopped holding, a broken link, or an ADR about other code keeps it a place that says so. A ticket link is left to § Known and Came back of the run. Before it gives advice on a hack, the helper reads the history of its line with `../../core/history/trail.py`: when it came, the PR and issue behind it, and what its fix would be. One row per hack, unless one fix covers several. The advice:

- `fix`: a ticket with its fix, as a cast that a type the repo now has makes needless;
- `keep-and-mark` with a ticket, when the hack stays until a fix can come;
- `keep-and-mark` with a comment, when it stays for good: one or two lines at the place that say what it works around and why it stays.

`choice` is true when the fix is unclear, or when the hack may still be needed.

## Borders

Some finds look like these kinds and belong to another skill. Leave them out of the report:

- The same code two times is a copy and belongs here. Two different ways to do one job, as `fetch` in one module and `axios` in another, belong to `audit-coding-standards`.
- A module that only passes calls on to the one under it belongs to the design skill, `audit-architecture`.
- A wait or a retry in a test file, as a `sleep`, belongs to `audit-coding-standards`. One in a CI workflow, as a retry flag, belongs to `audit-ci`.

## Search

From the repo root, list the files in scope with `git ls-files`, minus what the run leaves out. Then, per kind:

- **Comments**: find the comment lines with `rg -n`, using the comment markers of the languages present: `//`, `#`, `/*`, `--`, `<!--`, `;`. Keep only the files with a hit. A file's places are its comment lines.
- **Unused code**: every file that holds code, a script, or config. Prose, such as `.md` and `.txt`, is left out. The helper finds the places as it reads.
- **Copies**: pipe the same code, script, and config files to `python3 scripts/copies.py`. Each line it prints is one group, as `9 lines: src/orders.ts:12-24 src/billing.ts:40-52`. No line: no copies.
- **Hacks**: the same files as Unused code. The helper finds the places as it reads.

## Helper

One helper per kind, one per batch. Each brief holds the batch's files and the span start, and pastes in whole the sections named here:

- `comment-judge`: a batch of about ten files with comment lines. Its brief pastes § Always stays and § Kinds, Comments.
- `unused-judge`: a batch of about ten files. Its brief pastes § Kinds, Unused code, and § Borders.
- `copy-judge`: a batch of groups that hold about ten files in all; a group with more files is a batch of its own. Its brief holds the groups' lines and pastes § Kinds, Copies, and § Borders.
- `hack-judge`: a batch of about ten files. Its brief holds the full path of `../../core/history/trail.py` and pastes § Always stays, § Kinds, Hacks, and § Borders.

## Apply

- **Tickets.** A row on Unused code, Copies, or Hacks whose answer is `fix`, and a row whose answer is `keep-and-mark` with a ticket, is a ticket row, with its fix: `delete formatV1: no caller in the code, strings, scripts, or config`, `keep parseDate in src/dates.ts, call it from src/orders.ts and src/billing.ts`, or a workaround for a browser version the repo no longer supports.
- **Docs ticket.** Each comment edit is a line of the docs ticket, per `../../core/clean-codebase/run.md` § Docs ticket, part 2: its `path:line`, and its new text or `delete`. The ticket names the rule for each kind of edit, so its builder makes it:
  - delete: the whole line when the comment is the whole line, else only the comment and the space before it;
  - correct: replace the comment's text with the new text from the docs ticket;
  - long note of why: replace the note with its one or two lines from the docs ticket;
  - keep and mark with a ticket: add ` see #<n>` at the end of the comment, written ` see #<ticket of R4>` until the flow's step 5 fills it, in the repo's form for links when it has one;
  - keep and mark with a comment: write the one or two lines from the docs ticket in place of the comment.

  A tool line, as `// eslint-disable-next-line no-console`, gets the link or the reason on its own comment line above it instead, and above the whole stack when directives sit one over the other, as an `eslint-disable-next-line` over a `// @ts-ignore`, so each directive keeps its target. A place with no comment gets a new comment line above it, in the file's comment form, saying what it works around and the link or the reason, as `// cast until the API types land, see #123`.
- **No ADR.** The run files none: a reason the grill settles for a note or a hack is the text of its comment.
- **No code fix.** A `fix` on Unused code, Copies, or Hacks changes no code here: its ticket is the change.
- **Comment check.** The docs ticket's last Done-when line: `git diff -U0` on the code files where it edits comments shows each changed line is a comment line, or keeps its code outside the comment as it was, as `foo(); // loop` that becomes `foo();`.

## Examples

**User:** `/audit-tech-debt`

The scan holds 300 files and 4 copy groups: 12 comment, 30 unused, 1 copy, and 30 hack helpers. The report: `I found 7 things. I would fix 4. 2 need your choice. 1 is Known: an open ticket covers it.` `Comments that repeat the code` is Still spreading, with 3 new places since the last run. The grill asks two questions: the Safari hack gets a ticket, and an `as any` in `src/api/user.ts:40`, whose trail shows PR #88 added it until the API types land, is kept and marked with a ticket. The gap check finds nothing. The change list holds 3 tickets, an epic: a docs ticket with 252 comment edits, one of them the long note in `src/orders/retry.ts` cut to two lines, then the two fixes. The user says go, then go again on file-epic's breakdown. `docs → #124 (epic #123)`, `R3 → #125 (epic #123)`, `R4 → #126 (epic #123)`; step 5 fills ` see #126` on the `as any` line of #124, and adds a line in the Run table.

**User:** `/audit-tech-debt src/billing`

The search finds comments in 6 files: 1 helper. Every comment there always stays. The page says `I found nothing to change.`, and the run ends with nothing filed.
