---
name: cut-agent-cost
description: "Find what your coding agents cost and why, over every chat on this machine and on the machines linked in T3 Code: a model stronger than its job needs, chats that grow too long, chats resumed after a break, a heavy start, large tool outputs. Show the finds in a report, the biggest saving first, then grill the choices and file the fixes as issues, with no file changed."
disable-model-invocation: true
---

Paths in this skill are relative to its real folder: the one that holds this `SKILL.md`, after links are followed, as `realpath` prints it. Before you run or read one of them, put that real folder's absolute path in front of it.

First, before you read anything else, follow `../../core/launch/move-chat.md` with the skill `cut-agent-cost`, which can move this chat to the job's model. `--here` right after the skill's name keeps the chat's model.

You find where the agents' money went and what would save the most. The numbers come from scripts over every session log, never from reading transcripts. You change no file: the output is a report, a grill, and issues.

Words from `CONTEXT.md` § Agent cost: **starting load**, **saving**. ADRs under `docs/adr/`, and the `## Docs to write` text in open issues, are defaults, per `../../core/adr/adrs.md` § Auditing.

Facts come from reading, per `../../core/subagents/facts.md`. Say one line as each step starts, as `2. Spend.` Write every output file to a scratch folder outside every repo.

## Steps

1. **Scope.** The default is `--all-projects` and the last 30 days. Read the user's words for two things.
   - **Place.** A project they name, or `this project`: `--root` for its main checkout (the first `worktree` line of `git worktree list --porcelain`), for every other worktree it lists, and for each folder `bash ../../core/git/checkout.sh folders <main checkout>` prints.
   - **Span.** `--since D` and `--until D`, days as `YYYY-MM-DD`: `today` is `--since <today>`, `last 2 weeks` is `--since <today minus 13 days>`. Words you cannot turn into days: say `I cannot read "<words>" as a span. Use one of: today · last 2 weeks · since Monday · from 2026-12-01 to 2026-12-15` and stop.

   Done when you hold the flags.

2. **Spend.** Run `python3 scripts/spend.py <flags> > <scratch>/spend.json`. It takes about half a minute for a month of chats; its docstring, and that of `scripts/causes.py`, explain each key. A `stop:` line: say it and end the run.

3. **Machines.** Only with all projects, and only in T3; else go to step 4 with no other machine. List the linked machines per `../../core/subagents/harness.md` § T3. On each one that answers, start a chat there on a tier-1 model of `../../core/subagents/model-tiers.md`, all of them in one message, with the days `since` and `until` of `spend.json`:

   ```
   Run this command and reply with its output alone, no other word. Change nothing.
   python3 "$HOME/.agents/skills/cut-agent-cost/scripts/spend.py" --all-projects --since <day> --until <day> --totals
   ```

   Save each answer's JSON as `<scratch>/<machine>.json`. A machine that is off, has no such script, or gives no JSON goes in the report with that as its `why`, and the run goes on.

   Done when every linked machine has its totals or its `why`, and each chat you started is archived.

4. **Finds.** Look at all five kinds in `causes`, the groups with the most `usd` first:

   | Kind | What costs | Its saving |
   |---|---|---|
   | `model` | a job on a model stronger than it needs | `saving_usd` of the `cheaper` row you pick |
   | `long` | a chat past 200,000 tokens, which every request sends again | the part of `usd` that the requests after the new cut point paid |
   | `resumed` | a chat resumed after its cache was gone | `usd` of the breaks the fix avoids |
   | `start` | a big starting load | `usd_per_10k` for each 10,000 tokens the fix takes off |
   | `output` | a tool output over 20,000 characters, which stays in the chat | the part of `usd` the cut text paid |

   For each one:
   - **Cause.** Find the line that makes it so: a skill, a subagent's file, a config, `AGENTS.md`, a script that prints too much. Explorers read, per `facts.md`; `examples` names up to 5 logs per group. No cause found: it is a line in `notes`, not a find.
   - **Fix.** The change to that line. Not doing the work at all beats doing it for less.
   - **Saving.** What the fix takes off, in dollars over the days read, never the whole `usd` of the group. Say in `why` which count it rests on.
   - **Home.** `python3 ../../core/git/home.py <path>` names the repo that holds the file the fix changes, so a fix in a skill goes to that skill's repo. A setting of this machine has the home `machine` and a command the user runs. A file in no GitHub repo: one line in `notes`.
   - **Known.** `gh issue list --repo <home> --state open --search "<two or three words>"`: an open issue that is clearly this problem goes in `known`. The call fails: the chat says so, and `known` stays empty.

   **A cheaper model** needs two more things. First judge the job, by what its file or skill asks for, against `../../core/subagents/model-tiers.md` § Tiers and § How to pick: a job that needs the tier it runs on is no find, whatever the scores say. Then take the `cheaper` row that fits the tier the job needs, and write the `trial`: about 5 past jobs from `examples`, run again on the cheaper model, and what must be as good as before. The scores say which model is worth a trial, never that it is good enough. An empty `cheaper` gives no number to save: write a line in `notes` that the job needs less, with the group's `why`, and name no model.

   Done when each kind has its finds or is ruled out.

5. **Report.** Write `report.json` by `references/report.md`, build the page with `python3 scripts/build_report.py <report.json>`, and show it per `../../core/page/open.md`, with no find too. The script leaves out each find under 1% of spend.

   No find on the page: say `Nothing costly: $<total> over <days> days.`, or, when it printed `total: not measured`, `Nothing could be measured: <the first reasons in not_measured>.` Give the link and end the run with no grill.

6. **Chat.** One line per find, as the script printed it: `1 The explorer runs on a stronger model than it needs · $30 · 16%`. With a `model` find, one more line: `Model scores: Priors, https://mypriors.com/benchmarks/aa-frontiercode-2-0`. Go straight on to step 7.

7. **Health flow.** Read `../../core/clean-codebase/health-flow.md` and follow it. This skill gives it:

   - **Finds**: each find on the page, its id its number there, its advice its fix, its type most often `perf`. A find is a choice when its fix needs a fact only the user holds, such as whether they use a tool, or takes away something they see. A known find gets a comment on its issue with the new numbers, when the issue does not hold them yet.
   - **Repos**: each find's home. An issue follows `../../core/github/issue-rules.md` § Written for a stranger, Nothing of the source repo: leave out the name, the `owner/name`, the folders, and the log paths of every project but the home, and the names of the user's machines.
   - **Talk**: what each choice could make worse, and how the fix would be undone.
   - **Docs**: none.

   A find with the home `machine` is no ticket. The change list shows it in a part of its own, `You run: <n>`, with its command. After the go, or at once when the list holds nothing to file, show each command again and put it on the clipboard with `../../core/copy.sh`. The user runs it, not you.

   A ticket's Done when names the number that must fall, now and after, as `starting load of an explorer: under 20,000 tokens, 52,000 now`. For a `model` ticket it is the result of the trial, then the switch: `5 past explorer jobs on the cheaper model find every fact the first runs found; then the tier table names it`. The trial fails: the ticket closes with no switch.

## Examples

**User:** `/cut-agent-cost`

This machine, 30 days, all projects: $100. A laptop answers with $90, and a desktop is off, so it goes in as not measured. The biggest `model` group is the explorer: $48 on a tier-4 model for a job that looks up facts. Its `cheaper` row saves $30, and the trial is 5 past lookups. Ship chats past 200,000 tokens cost $40, and a fresh chat for the review step would take off $22. A large test output costs $0.90, under 1%, so the page leaves it out. The grill asks about one find, two tool servers the user may still want. The change list holds two tickets in the skills' repo and one command for the user.

**User:** `/cut-agent-cost this project, today`

`--root` for each folder of the project and `--since <today>`. $2 in 4 chats, every group a few cents. `Nothing costly: $2 over 1 day.`, the link, and the run ends.
