---
name: audit-agent-files
description: "Sweep a repo's agent files line by line: what repeats the code, what a program owns, what needs judgment, and which files no agent opened. Show them on a report page, talk through your choices, and after your go file tickets, with no text edited."
disable-model-invocation: true
---

Paths in this skill are relative to its real folder: the one that holds this `SKILL.md`, after links are followed, as `realpath` prints it. Before you run or read one of them, put that real folder's absolute path in front of it.

First, before you read anything else, follow `../../core/launch/move-chat.md` with the skill `audit-agent-files`, which can move this chat to the job's model. `--here` right after the skill's name keeps the chat's model.

Every line of an agent file costs attention on each run that loads it. A line that only repeats the code goes stale, a rule a program could check is a rule the agent can miss, and a file no session opens is read by no one. This skill sweeps the agent files of one repo, puts each line in one of three groups (it repeats the code, a program owns it, or it needs judgment), and shows each file no session opened. After the user's go it files a ticket for each fix. It changes no text: each fix is a ticket.

Read `../../core/subagents/facts.md` first: you are the brain, helpers retrieve, short lookups are yours. Read `../../core/adr/adrs.md` § When to offer an ADR, § Reading the active ADRs, and § Auditing too: they give the bar an ADR has to pass, which ADRs are active, and how a row about one reads.

Then read `../../core/clean-codebase/run.md` and follow it whole. It scans and reports, then hands the rows to the health flow of `../../core/clean-codebase/health-flow.md`: grill, gap check, change list, file, and links. It asks this skill for four things: § Kinds, § Search, § Helper, and § Apply, below. Before the run's Scan, take two steps of your own:

1. **Window.** 30 days back from today, or the window the user names, any way they name it, as `last 60 days`, `since 2026-11-01`, or `from 2026-10-01 to 2026-10-31`. Turn it into a `--since` day and, when it has an end, an `--until` day, both `YYYY-MM-DD`. Words that name no date range: say `No date range in "<words>": name one, as last 60 days or from 2026-10-01 to 2026-10-31.` and stop.
2. **Read count.** Run

   ```bash
   python3 scripts/read_count.py --root <repo root> --since <day> [--until <day>]
   ```

   and hold its JSON: each tracked file's `reads`, each skill's `runs`, the `everywhere` files, and the `homes`. Each `harnesses` entry with an `error` goes to the rows file's `not_checked` as `Read count, <harness>: <error>`, each `unread` line as `Read count, <line>`, and a non-empty `unreadable` list as `Read count, <n> session logs could not be read`, so a never-opened row may miss their reads. The harnesses counted are those with no `error`. A `sessions` of 0: `not_checked` gets `Never opened, no session in the window <since> to <until>`, and no never-opened row is made.

   Done when the JSON is held and each failed harness is in `not_checked`.

## Kinds

Four report kinds, in this order. Each row's `reason` holds the read count of each file it names and, for a file in a skill, how often that skill ran, from the read count's JSON, as `read 4 times in 30 days (claude, codex, antigravity); skill demo ran 3 times`.

### Repeats the code

Id `repeats`, title `Repeats the code`. Two kinds of row:

- **Says what the code says**: a line that only says what code, config, or a file name already shows, as `scripts/check.sh runs the checks` beside that script. Advice `fix`: delete it. One row per file.
- **No longer true**: a line the code contradicts, as a flag the script no longer takes. Advice `fix`: correct it. One row per file. A README that no longer matches its skill is a No longer true row.

A README is never a row to cut: a line in one is a row only to correct it, or as a row of § A program owns it. An ADR is judged whole, as the ADR row of § Needs judgment, and makes no row here.

### A program owns it

Id `program`, title `A program owns it`. Three kinds of row:

- **A program checks it**: a rule a script, a blocking hook, a CI job, or a lint setting already enforces. Advice `fix`: the program takes over, its error says the fix, the line goes; in an ADR the line stays.
- **A program could check it**: a rule with a fixed shape, as a path, a name, a line count, or a banned word, that no program checks yet, from any file, ADRs and READMEs included. Advice `fix`: a check whose error says the fix, then the line goes; in an ADR or a README the line stays.
- **Error does not say the fix**: a check that owns a rule but prints an error that does not say what to change, as `scripts/hook-lines.sh` prints only `bad hook line`. One row per check. Advice `fix`: an error that names what to change.

A reminder hook, one that only puts text in front of the agent again, as `hooks/turn-reminder.sh`, is not a program that owns a rule: its rule is a row of A program could check it, or needs judgment.

### Needs judgment

Id `judgment`, title `Needs judgment`. A line only an agent's judgment can apply stays as text and makes no row, except:

- **No-op**: a steering line that changes nothing, one the agent obeys with no line at all, as `write clear code`. Advice `fix`: delete it.
- **Steering file**: an `AGENTS.md` or `CLAUDE.md` that is large, near its 200-line limit or full of lines another file holds. Advice `fix`: move its steering to standards or checks.
- **ADR**: an ADR that shows one or more of these signs. One row per ADR, and the reason names each sign with its proof:
  - it repeats what the code, `CODING_STANDARDS.md`, or `CONTEXT.md` already says;
  - it fails the deletion test of `adrs.md` § When to offer an ADR;
  - the code contradicts it;
  - its legacy `status:` line marks it `proposed`, `deprecated`, or `superseded`, per `adrs.md` § Reading the active ADRs.

  `choice` is always true, since an ADR changes only with the user's approval; a Known row alone asks nothing, per the run, and files nothing. Advice `fix`, with one of three: edit it in place, delete it, or, when the code drifted from a decision whose reason still holds, fix the code.

### Never opened

Id `never-opened`, title `Never opened`. One row per `.md` file in scope whose read count is 0; a skill's `SKILL.md` goes by its skill's run count instead. The reason names its count, the harnesses counted, the skill that names the file (`rg -l <path from the skill's folder> skills/`), and how often that skill ran, as `read 0 times in 30 days (claude, codex); named by skill demo, which ran 2 times`. `choice` is true: whether the file stays is the user's, and no rule deletes it. The advice is your pick.

`AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, rules files, hooks, and agent files (`agents/*.md`, `skills/*/agents/*.md`) never get a never-opened row: they load without a read.

## Search

From the repo root, list the agent files with `git ls-files`, minus what the run leaves out: `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `CODING_STANDARDS.md`, `CONTEXT.md`, `CONTRIBUTING.md`, and every file under `rules/`, `hooks/`, `skills/`, `agents/`, `docs/`, `.claude/`, and `.cursor/rules/`, plus each `.md` file of the read count's `everywhere` list. These are the places.

Then list the programs, for the helper's brief: the files under `scripts/` and `.github/workflows/`, the lint configs, and the hook files.

No agent file: the rows file has no rows, and its `not_checked` holds `Agent files, this repo has none`, so the page says so, and the run ends there.

## Helper

`text-judge`, one per batch of about ten agent files, judges the first three kinds in one pass. Never-opened rows come from the read count, with no helper. Each brief holds the batch's files, the span start, the list of programs from § Search, and the full path of `../../core/adr/adrs.md`, and pastes § Kinds whole.

## Apply

- **Tickets.** Every row answered `fix`, and every row answered `keep-and-mark` with a ticket, is a ticket row, with its fix as its advice says: `delete the line in skills/demo/SKILL.md:12 that repeats scripts/check.sh`, `scripts/check.sh checks the subject length, its error names the limit, the line in AGENTS.md:40 goes`, or `delete docs/old-guide.md`. A fix that edits or deletes an ADR goes under its ticket's `## Docs to write`, per `../../core/github/issue-rules.md` § Docs to write, so a review of the PR finds the approval.
- **No edits.** The skill changes no text: its only doc entries are the ADR ones on their tickets, and the run writes only the Run table line, outside the repo.

## Globals

With `check globals too` in the request: after this run ends, each repo in the read count's `homes` that is not this one gets the whole sweep again, from step 1, with that repo as the repo: its own scope, rows file, page, and issues there. No other home: say `This repo holds the global files; one sweep covers them.`

## Examples

**User:** `/audit-agent-files`

The read count covers 30 days: 865 sessions from three harnesses. The scan holds 410 agent files: 41 helpers. The report: `I found 9 things. I would fix 6. 3 need your choice.` A line in `AGENTS.md` that repeats the subject limit of `scripts/check.sh` is a row of A program checks it; `scripts/hook-lines.sh` and its `bad hook line` is a row of Error does not say the fix; three docs no session opened are never-opened rows. The user keeps one doc and drops two. The change list holds 7 tickets in an epic. The user says go, then go again on file-epic's breakdown. The ticket lines, a line in the Run table, and no file changed in the repo.

**User:** `/audit-agent-files last 60 days, check globals too`

The window runs from 60 days back. The sweep runs on this repo, then on the repo the skill links lead to, with its own page and its own tickets there.
