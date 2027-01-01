---
name: audit-speed-and-cost
description: "Find what makes an app's users wait and what its code makes the owner pay for: repeated database trips, huge payloads, noisy logs, jobs nobody needs. Measure each problem on a local copy, read the providers' usage and bills, show the biggest saving first in a report, then grill the choices and file the fixes as issues, with no file in the repo changed."
disable-model-invocation: true
---

Paths in this skill are relative to its real folder: the one that holds this `SKILL.md`, after links are followed, as `realpath` prints it. Before you run or read one of them, put that real folder's absolute path in front of it.

First, before you read anything else, follow `../../core/launch/move-chat.md` with the skill `audit-speed-and-cost`, which can move this chat to the job's model. `--here` right after the skill's name keeps the chat's model.

Reading the code only names a **suspect**. A suspect becomes a **problem** when you have put a number on it. You audit the whole project, for the people who wait on it and the owner who pays for it. The output is a report, a grill, and the issues the health flow files.

Words from `CONTEXT.md` § Speed and cost audit: **not measured**, **switch-off test**. ADRs under `docs/adr/`, and the `## Docs to write` text in open issues, are defaults, per `../../core/adr/adrs.md` § Auditing. Facts come from reading, per `../../core/subagents/facts.md`.

Three borders with other audits: what agents wait on and how fast CI runs are no suspects here, and one slow thing the user already named goes to triage.

## Read only

These hold for the whole run:

- **Providers**: run only commands and API calls that read usage, limits, metrics, and bills. A login often has the power to change things, so check each command in the provider's docs before its first run. A read that costs money waits for the user's yes.
- **The live app**: every request, query, and job you time runs on the local copy. The live app's own numbers come from its providers.
- **The repo**: every file you write, switch off, or install goes in a copy or a scratch folder.
- **Secrets**: a login or a token stays out of chat, files, and output.

## Steps

Print one line as each step and each round starts, with what it holds, as `1. Providers: Vercel, Neon, Sentry.` or `Round 2: 5 helpers, 4 problems found so far.`

1. **Providers.** Find every outside service the project runs on or pays for: its deploy files, its config, its packages, the names in its env files (the names alone), and its docs. Read `references/providers.md` and try the login check of each one.

   Name them all in one message, each with `can read` or the login it lacks. Each one you cannot read: give the command that logs in, or the env var for a read-only token, and where it comes from. The user can log in or say skip, for each. Wait for the answer; with no login missing, go on at once. A provider with no way to read it counts as a login you lack: ask for a page or a file of its numbers, or say skip. A skip puts each suspect that needs that login under Not measured.

   Done when each provider can be read or is skipped.

2. **Numbers.** From each provider you can read, save the last 30 days to one file each in a scratch folder: usage, limits with how much of each is used, the bill by item, and, where it has them, the slowest and most called routes, queries, and jobs. Done when each file holds its numbers or its error.

3. **Local copy.** `bash ../../core/git/base-tree.sh <checkout> <default branch>` prints `BASE_TREE` and `BASE_SHA`. That is the copy **as it is**. Add the **throwaway** copy at the same commit, where slow parts get switched off: `git -C <BASE_TREE> worktree add --detach <scratch folder>/off <BASE_SHA>`.

   Set up both as the repo's docs say, in the production build. Before the first start, read each address and key name in their settings: each points to this machine or to a service's test mode. Data is made up, in a database of its own, by the repo's seed when it has one. Then start the app and open one page or run one command.

   It does not start after a real try, or a setting can only point at the live service: hold the reason as `local`. The run goes on with the providers' numbers as its only source, and every suspect that needs a time is not measured.

   Done when both copies answer, or `local` holds why not.

4. **Lines.** Set the three lines of `references/report.md` § Lines from this project's own numbers, each with its reason in one sentence: what a person here notices and how often a path must run to matter, what part of this bill is worth a pull request, and how close to a limit is close here at its present growth. Done when each line has its numbers and its `why`.

5. **Rounds.** At most three rounds. Each one:

   - **Search.** Start one `suspect-finder` per area, all in one message, per `../../core/subagents/facts.md` § Skill agents. The areas fit the project:

     | Project | Areas |
     |---|---|
     | web app | database, network, screen, background jobs, bills |
     | command line tool | start time, memory |
     | another kind | the ones above that its users wait on or its owner pays for, as database, background jobs, and bills for an API |

     Each brief holds the area, the path of `BASE_TREE`, the files of step 2, the kind of project, and each problem and suspect found so far with its places. Each round starts new helpers.
   - **Join.** The same mistake in many places is one suspect with all its places. So are two suspects that one fix takes out, or the same saving counts twice. One that is already found, or that an ADR settles, goes.
   - **Measure.** Read `references/measure.md` and put a number on each suspect, one at a time, with no helper and no other heavy work running. Give each problem its risk, its fix by `../../core/perf/fix-order.md`, and its target. One you cannot measure goes in `not_measured` with what it needs.
   - **Known.** `gh issue list --state open --search "<two or three words>"`: an open issue that is clearly this problem goes in `known`. The call fails: say so, and leave `known` empty.
   - **Sort.** Add the problems to `report.json`, by `references/report.md`, and run `python3 scripts/build_report.py <report.json>`. Its last line decides: `new in round <n>` with an id starts the next round, and `none` ends the search with `stopped` as `dry`. Round three with an id ends it as `cap`.

   Done when `stopped` is set.

6. **Report.** Stop the app, and remove what you made: the database, the throwaway copy with `git -C <BASE_TREE> worktree remove --force <scratch folder>/off`, then the copy as it is with `bash ../../core/git/base-tree.sh --remove <BASE_TREE>`. Do this after an error too.

   Build the page once more and show it per `../../core/page/open.md`. Chat gets the link and one line per problem the script calls `ticket`, in its order, as `P1 The orders page asks the database once per order · 1,240 → 180 ms with 5,000 orders · low risk`. Say when the search stopped at the cap, and when the app did not start.

   No `ticket` line: say `No problem is worth a ticket.` with the link, and end the run with no grill. Else go straight on to step 7.

7. **Health flow.** Read `../../core/clean-codebase/health-flow.md` and follow it. This skill gives it:

   - **Finds**: each problem the script calls `ticket` or `known`, its id the script's, its advice its fix, its type `perf`. It is a choice only when `ask` holds a downside the user should weigh. A known find gets no change.
   - **Repos**: the repo of this project.
   - **Talk**: what the fix costs the user, in the words of `ask`, and your pick. Also run, when the user changes a line of the report: put the new number and its reason in `report.json`, build again, say which problems moved, and go on with the tickets the script now names. A problem that became a ticket and has an `ask` joins the open decisions.
   - **Docs**: none.

   In the change list, each find's line ends with its baseline and its target, as `P1 · src/orders/list.ts:42 · 1,240 ms → under 300 ms`. The user can change a target or a line of the report there too, before the go.

   Each ticket holds, per problem, the two lines a `perf` issue has: `Baseline:` the number now, with its case, median, spread, run count, tool, and machine, or the count, its price, and the days it covers; and `Target:` the number the user agreed to. One Done when line names the target. The switch-off number goes in Context as the most a fix can save.

## Examples

**User:** `/audit-speed-and-cost`

A web shop on Vercel and Neon. Vercel can be read; Neon has no login, and the user says skip. The bill is 120 USD a month, so the money line is 5. Round 1: five helpers, nine suspects. `GET /orders` takes 140 ms for a new account and 1,240 ms for one with 5,000 orders; with the query per order switched off it takes 180 ms. The request logger writes 80 GB a month at 0.50 USD a GB. Two tickets, so round 2 starts; it finds one more, and round 3 none. A missing text index needs Neon, so it is not measured. The grill asks one thing, whether failed requests keep their body in the log. The change list shows three tickets with their targets.

**User:** `/audit-speed-and-cost` in a command line tool

No provider and no bill. Two helpers, for start time and memory. `tool --help` takes 610 ms; with the import of the cloud package switched off it takes 90 ms. Round 2 finds nothing new. One ticket, no downside to weigh, so the run goes to the change list with no question.
