# The health flow

Paths in this file are relative to its own folder, after links are followed. Before you run or read one, put that folder's absolute path in front of it.

What a codebase-health skill does after its report, in five steps: grill, gap check, change list, file, writes. The six skills are `audit-architecture`, `audit-coding-standards`, `audit-tech-debt`, `audit-ci`, `audit-agent-sessions`, and `audit-agent-files`. Why one flow: `../../docs/adr/0058-unify-health-skill-flows.md`.

Every issue a health run files is clear enough to build: a find whose fix stays unclear is settled in the grill or dropped.

## What the skill gives

The skill that reads this file gives four things:

- **Finds**: each find of its report, with its id (`R2`, `card 3`), its advice, its type (the leading word of an issue title, per `../github/issue-rules.md` § Types), its size by `../sizing/size.md`, and whether it is a **choice**: the right answer needs a fact only the user holds. A find that an open issue already covers is **known**: the skill says whether it gets no change or a comment on that issue.
- **Repos**: the repo each find files in: the one the run reads, unless the skill names another for a find.
- **Talk**, when the skill has one: what a decision asks for its finds, and each step that runs during the grill when the user asks for it.
- **Writes**: the local writes the skill makes after filing, in order, and the finds whose `#<n>` each write links. A skill that changes no file in its repo gives `none`.

The skill has built its report, shown it, and given its link before step 1. No find and no write: the report says so, and the run ends there. It starts no grill, files nothing, and writes nothing.

## 1. Grill

Sort the finds into decisions. A find that is not a choice gets no question: its advice is its answer. A known find gets no question. Finds that one answer settles, such as three `TODO` comments that wait on the same fix, are one decision. A big find, or a find alone, is one decision.

No decision is open: go to step 2.

Else start the `grill` skill in the same message as the report link, with the caller's block that `../../skills/grill/SKILL.md` § Seed names:

```
Start the grill skill. Seed: the report <link> and <its rows file or its cards>. Open decisions: <one per decision, with its finds>. Close out: text. Then continue at step 2 of the health flow.
```

A skill with a Talk: each open decision also carries what the Talk asks for it, as `<decision>, with its finds; ask: <what the Talk asks>`, and the block adds `Also run: <each step the Talk names>, when the user asks for it.` before `Close out: text.`

`Close out: text.` keeps the grill from writing files: it hands back each doc entry it settled, with `already true` or `with code`.

A find whose fix is still unclear is settled in the grill, or the user drops it. A dropped find gets one line in chat: `R4 dropped: run /triage to find its cause` for a bug whose cause is not known, else `R4 dropped.`

The user stops the grill: say `Stopped: nothing filed or written.` and end the run.

Done when every find has an answer: its advice, the user's pick, or dropped.

## 2. Gap check

Two or more finds are left, after the grill or with no grill: start `gap-checker` once, per `../subagents/facts.md` § Skill agents. Its brief holds the report link as the source, each find's answer with its reason, each option the user turned down with why, the shape `<n> finds, not yet grouped into tickets`, the repo folder, and the full path of `../subagents/facts.md`. Nothing else: no chat.

Sort each finding. A Gap the chat already answered is `already settled`. A Wrong fact is never settled by the answer whose reason it disproves. Ask each other finding in chat, one question per message, in the format of `../grill/grilling.md`, its code proof on the `Seen:` line, and change the finds' answers by the replies.

Hold one line for the change list: `Gap check: <n> found · <a> asked · <s> already settled`, `Gap check: none found`, `Gap check: failed · <why>` when the checker errs, refuses, or hits a usage limit, or `Gap check: skipped · <n> find` when fewer than two finds are left.

Done when every finding is answered or already settled.

## 3. Change list

First group the ticket finds of each repo into as few tickets as the work allows. A ticket is one issue and one PR, so work that belongs together is filed, planned, and reviewed once. Finds share a ticket when all three hold:

- the finds have one type, as `refactor` or `fix`;
- one PR would do them together, and a reviewer reads it as one change: they change the same files or the same module, they are the same kind of fix, or one answer in the grill settled them;
- the ticket stays XL or smaller, the limit of an epic child, so it fits one fresh window and one PR.

A find that shares no file, module, or kind of fix with another gets a ticket of its own. Number the tickets in list order: `Ticket 1`, `Ticket 2`.

Place each ADR the grill handed back:

- `with code`: on its ticket, under `## Docs to write`, per `../github/issue-rules.md` § Docs to write.
- `already true`, from a skill with writes: in its writes, before the edits that link it.
- `already true`, from a skill whose writes are `none`: on the first code ticket of its repo, under `## Docs to write`. Its repo has no ticket: step 5 writes it.

Then print one list in chat, each part with its count and its lines, one block per repo when the run files in more than one:

```
Change list
Tickets: 3 for 5 finds · an epic
  Ticket 1: R2, R5, R7 · refactor · S · delete the unused date helpers
    R2 Unused: formatV1 · src/dates.ts:12
    R5 Unused: formatV2 · src/dates.ts:40
    R7 Copies: parseDate in 2 files · src/orders.ts:8
  Ticket 2: R3 · fix · S · Hack: Safari drops the first event · src/event.ts:12
  Ticket 3: R4 · fix · M · retry the payment once on a timeout · src/pay.ts:40
Comments: 1
  R6 → comment on #88
Dropped: R8 (run /triage to find its cause)
Rules: 1
  Comments: a TODO links its ticket. (you)
Lint settings: none
Edits: 251 comment edits in 40 files
ADRs: 1
  docs/adr/<next>-why-orders-retry-twice.md, already true, written locally
Docs: none
Gap check: 4 found · 3 asked · 1 already settled
```

The `Tickets` line names how its repo files: `an epic` for two or more tickets, `one issue` for one. `Docs` holds each doc entry the grill handed back that is not an ADR, as a `CONTEXT.md` term. A part with nothing in it says `none`.

Then `Say go, or name a line and what to change.` and wait. A change, as `split R7 out of Ticket 1` or `join Ticket 1 and Ticket 2`: make it, print the list again, and wait again.

The user stops before the go: say `Stopped: nothing filed or written.` and end the run.

The list holds a ticket or a comment, and GitHub cannot be reached (the skill's own check, or `gh repo view <repo>`, failed): print the list, then `GitHub cannot be reached: nothing filed or written.` with the error line, and end the run. A list with no ticket and no comment needs no GitHub.

Done when the user said `go`.

## 4. File

After the go, file each repo in list order, before any local write, so each `path:line` still matches the commit GitHub has. Each ticket goes to its skill as the chat's last words: its title and type, the checkout path, each find with its places and its fix, and its doc entries under `## Docs to write`. An `already true` ADR that step 3 put in the writes goes on no issue, since step 5 writes it. The issue body names every find and its places, so a later run's search finds it by any find.

- **Two or more tickets in a repo**: start the `file-epic` skill with all of them and the line `Small batch.`. Its cut and its chat review run as usual: show its breakdown, and wait for the user's `go` there. A split of one ticket into several issues keeps, for each find whose lint setting waits or whose write links its ticket, one issue that every other issue naming the find blocks, as a wide refactor's Contract; only that issue turns on the find's lint setting. Over 12 tickets: its Cap proposes a split by milestone, and the user picks. Its gate lists gaps in chat: ask each, one question per message, in the format of `../grill/grilling.md`, and drop the tickets the user names. Then file the tickets left in the repo by their count: two or more start the `file-epic` skill again with the answers and the line `Small batch.`; one starts the `file-issue` skill, per the next bullet; none files nothing in this repo.
- **One ticket in a repo**: start the `file-issue` skill with it and the line `No capture.`. Its gate lists gaps in chat: ask each, one question per message, in the format of `../grill/grilling.md`, then start `file-issue` again with the answers, or drop the ticket when the user says so.
- **A comment**: read the issue with `gh issue view <n> --repo <repo> --comments`, and post only what it does not hold yet, with `gh issue comment <n> --repo <repo> --body-file <file>`.

A ticket dropped at a gate takes with it each write that links its finds: step 5 skips those writes. An `already true` ADR it carried moves to the first code ticket left in its repo; with no code ticket left, step 5 writes it, as it writes an ADR whose repo got no ticket.

One line per ticket or comment in chat: `R2, R5, R7 → #123 (epic #120)`, `R3 → #124`, or `R6 → comment on #88`. Each find's ticket is the issue its ticket filed. When the `file-epic` review splits a ticket into several issues, each find's ticket is the issue that finishes it: the one that every other issue naming it blocks. A write that links a find's ticket, as a `see #<n>` comment or an `Old way: moment (#<n>)` mark, links that number.

A filing that fails, an epic cut short included: stop before any local write. Say `Not filed: <ticket or repo>, <the error line>. Nothing written.`, list the issues filed so far, and wait. On `continue`: `file-epic` creates only the rest, per its step 7, `file-issue` files each ticket not yet filed, and each comment not yet posted is posted. Then step 5 runs with every number.

Done when every ticket and comment of the list has its line.

## 5. Writes

After every ticket of the list exists:

- A skill with writes: run them in the order it gives, each `#<n>` from step 4.
- A skill whose writes are `none`, with an `already true` ADR whose repo got no ticket: in this repo, ship it as `docs/adr/<next>-<slug>.md` per `../../skills/grill/SKILL.md` § Close out, No work follows, with the branch `docs/adr-<slug>` and no issue line. In another repo: print `File this ADR in <owner/repo>:`, its path, and its full text in a fenced block.

Done when each write ran, and each ADR is in a PR or in chat.
