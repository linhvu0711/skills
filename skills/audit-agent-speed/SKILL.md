---
name: audit-agent-speed
description: "Find what past coding sessions waited on and what filled the machine: slow commands, sleep loops, work done twice, agents that slow each other down, a full disk or memory. Run the worst commands again to measure them, show the finds in a report, the biggest win first, then grill the choices and file the fixes as issues, with no file in the repo changed."
disable-model-invocation: true
---

Paths in this skill are relative to its real folder: the one that holds this `SKILL.md`, after links are followed, as `realpath` prints it. Before you run or read one of them, put that real folder's absolute path in front of it.

First, before you read anything else, follow `../../core/launch/move-chat.md` with the skill `audit-agent-speed`, which can move this chat to the job's model. `--here` right after the skill's name keeps the chat's model.

You find where agents lost time or ran out of compute, and what would give the most back. The numbers come from scripts over every session log, never from reading transcripts. You change no file in the repo: the output is a report, a grill, and the issues the health flow files.

Words from `CONTEXT.md` § Agent speed: **wait**, **win**, **risk level**. ADRs under `docs/adr/`, and the `## Docs to write` text in open issues, are defaults, per `../../core/adr/adrs.md` § Auditing.

Facts come from reading, per `../../core/subagents/facts.md`. Say one line as each step starts, as `2. Waits.` Write every output file to a scratch folder outside every repo.

## Steps

1. **Scope.** Read the user's words for two things.
   - **Span.** None named: the last 30 days, the script's default. Else turn it into `--since D` and `--until D`, days as `YYYY-MM-DD`: `today` is `--since <today>`, `last 2 weeks` is `--since <today minus 13 days>`. Words you cannot turn into days: say `I cannot read "<words>" as a span. Use one of: today · last 2 weeks · since Monday · from 2026-12-01 to 2026-12-15 · all projects` and stop.
   - **Place.** This project: `--root` for the main checkout (the first `worktree` line of `git worktree list --porcelain`), for every other worktree it lists, and for each folder `bash ../../core/git/checkout.sh folders <main checkout>` prints. `All projects`: `--all-projects` in place of the roots.

   Done when you hold the flags.

2. **Waits.** Run `python3 scripts/waits.py <flags>`. It takes about half a minute for 1,000 sessions; its docstring explains each key. No sessions: say `No sessions in <span>.` and stop. Hold each `error` of a harness, each `unread` line, and each `unreadable` log for the report.

3. **Machine.** Run `python3 scripts/machine.py <each root, or the folders of the worst commands>`.

4. **Measure.** A wait is only an upper limit, so run the worst commands again.
   - **Pick** up to ten commands from `commands`, the most wait first, that do work worth making faster. A wait loop is not one. Read the script each one runs before you run it.
   - **Leave out** each command that pushes, deploys, writes to a shared service or outside its own copy, or costs money. It is never run again, and `not_measured` says why. Unsure: leave it out.
   - **Copy** the repo of each command: `TMPDIR=<folder on disk> bash ../../core/git/base-tree.sh <checkout> <default branch>`. A temp folder that `machine.py` calls `in_memory` is no place for it. Install the packages there as the repo's docs say.
   - **Run** one command at a time, `python3 scripts/measure.py --folder <BASE_TREE> '<command>'`, by the rules of `../../core/perf/benchmark.md`. When the fix is another command or a setting, try it too: `'<old>' '<new>'` in one call runs them in turns. `load_before` near `cores` means other work was running: wait for it to end, or say so beside the number.
   - **Failed**: a command with `failed` goes in `not_measured` with that reason, and no win rests on it.
   - **Remove** each copy, also after an error: `bash ../../core/git/base-tree.sh --remove <BASE_TREE>`.

   Done when each picked command has its numbers or its reason, and no copy is left.

5. **Finds.** Look for all five kinds:

   | Kind | Where it shows | Its win |
   |---|---|---|
   | `slow` | a command with much `total_s` | the seconds the fix saves per run, times `count` |
   | `wait` | `wait loop`, and its `examples` | the wait past the moment the thing was ready |
   | `twice` | `repeats`, and a step two skills both run | `again_s` |
   | `clash` | `busy` far over `quiet` in the same command | the gap between the two medians, times the `count` of `busy` |
   | `full` | `limits`, a disk with little left, `history` near its limit | the GB it frees, or the hours its failures cost |

   For each one:
   - **Cause.** Find the line that makes agents do it: a script, a test setup, a config, a skill, `AGENTS.md`. Explorers read, per `facts.md`; the three `examples` name each log and its start, `at`. A quick command with one run of many minutes, as a `grep` of 570 s, most likely waited on a full machine, a `clash`: look for the heavy commands that ran at that time, and for its samples in `sar` when the machine keeps a history. No cause found: it is a line in `notes`, not a find.
   - **Fix.** Look for the change that makes it ten times faster first: skip the work, do it once, wait on a signal in place of a sleep, keep a cache. Then look for a smaller one. More cores or a bigger machine comes last.
   - **Win.** In hours over the days read, or in GB. Under about half an hour and under 1 GB: one line in `notes`.
   - **Risk.** `low`: the same result, only faster. `medium`: it changes how agents or tools work. `high`: it could let a bug through, as running fewer tests does.
   - **Home.** `python3 ../../core/git/home.py <path>` names the repo that holds the file the fix changes, so a fix in a skill goes to that skill's repo. A setting of this machine has the home `machine` and a command the user runs. A file in no GitHub repo: one line in `notes`.
   - **Known.** `gh issue list --repo <home> --state open --search "<two or three words>"`: an open issue that is clearly this problem goes in `known`. The call fails: the chat says so, and `known` stays empty.

   Agents that wait on CI are no find. Add up those waits in one line of `notes`, as `Agents waited 5 h on CI. /audit-ci makes CI faster.`

   The **main problem** is `waiting` when the machine was seldom near its limit and few commands failed on one, `compute` when it was often there or `clash` and `full` hold most of the win, and `both` when neither is clear.

   Done when each kind has its finds or is ruled out.

6. **Report.** No find: say `Nothing slow: <hours> h of wait over <n> sessions, and <how often the machine was near its limit, or that it keeps no history>.`, then each line of `notes`, `not_measured`, and `not_read`, and end the run with no grill.

   Else write `report.json` by `references/report.md`, build the page with `python3 scripts/build_report.py <report.json>`, and show it per `../../core/page/open.md`. Then one line per find in chat, as `1. Agents sleep while they wait · 12 h · medium risk · acme/agent-skills`, and go straight on to step 7.

7. **Health flow.** Read `../../core/clean-codebase/health-flow.md` and follow it. This skill gives it:

   - **Finds**: each find, its id its number on the page, its advice its fix, its type most often `perf`. A find is a choice when its fix needs a fact only the user holds, and a find of high risk is always asked, a known one too. A known find gets a comment on its issue with the new numbers, when the issue does not hold them yet; the user's answer to a known find of high risk goes in that comment, or drops it.
   - **Repos**: each find's home, this project first. In a home that is not this project, an issue follows `../../core/github/issue-rules.md` § Written for a stranger, Nothing of the source repo: leave out this project's name, its `owner/name`, its roots, and the paths of its logs. With all projects, that holds for each project but the home.
   - **Talk**: what each choice could break, and how the fix would be undone.
   - **Docs**: none.

   A find with the home `machine` is no ticket. The change list shows it in a part of its own, `You run: <n>`, with its command. After the go, or at once when the list holds nothing to file, show each command again and put it on the clipboard with `../../core/copy.sh`. The user runs it, not you.

   A ticket's Done when names the command, its median now, and the median to reach, as `pnpm typecheck: median of 5 under 10 s, 68 s now`.

## Examples

**User:** `/audit-agent-speed`

30 days of this project: 214 sessions, 41 h of wait. `wait loop` holds 14 h, and its examples lead to a release skill that checks a deploy with `sleep 60`. `pnpm typecheck` ran 410 times at 68 s; in the copy it takes 68 s again, and 6 s with a cache. `pnpm deploy:staging` is slow too, but it deploys, so it is not run. `/tmp` is in memory and 15 commands failed on a full disk. The report says waiting is the main problem. The grill asks about one find, running fewer tests before a commit, since its risk is high. The change list holds two tickets here, one in the skill's repo, and one command for the user.

**User:** `/audit-agent-speed today, all projects`

`--since <today> --all-projects`. 9 sessions, 20 minutes of wait, the longest command 40 s, and the machine was never near its limit. `Nothing slow: 0.3 h of wait over 9 sessions, and the CPU and memory were never near their limit.` The run ends.
