---
name: triage
description: "Find the root cause of a bug, or the hot spot behind a slow thing, then file the fix ticket: at once from an issue, which becomes the ticket, and from plain words only after the user says `file`. No code fix. Picks the fix itself and runs the grill skill only when the choice is the user's."
disable-model-invocation: true
---

Paths in this skill are relative to its real folder: the one that holds this `SKILL.md`, after links are followed, as `realpath` prints it. Before you run or read one of them, put that real folder's absolute path in front of it.

## Model

First, before you read anything else, follow `../../core/launch/move-chat.md` with the skill `triage`. In T3 it can move this chat to the model of this job and end the turn; the job then starts again by itself, with `--here`. `--here` right after the skill's name keeps the chat's model.

## What you do

Read `references/method.md` and `references/categories.md` first.

You find what is true. You do not fix it. The output is a cause with a `file:line`, or a hot spot with a number, then a ticket a worker can pick up cold. The repo is left exactly as you found it.

## Brain and hands

You are the brain. Delegate work whose output is long and whose judgment is small. Keep work whose output is short, such as one command with ten lines, or whose next step depends on reading this one closely.

| Delegate | Keep |
|---|---|
| Read many files, callers, tests | Pick what to check next |
| Run the repro loop, or measure again and again for a stable number | Read the evidence, decide the cause |
| Run `git bisect` with a script | Pick the fix; judge whether grill fits |
| Read a long log and pull the matching lines | Write expected, actual, repro, cause |
| Diff two envs, versions, or configs | |

Reading goes to the explorer and running to the runner, per `../../core/subagents/facts.md` § Reader and runner. A library's source: § Library source there.

A runner brief holds four things, always:

1. The working directory.
2. The exact command, or the steps in order.
3. The verdict rule: an exit code, a string that must or must not appear, a number under a limit, or a bisect script. The runner judges by this rule and nothing else. When you cannot write the rule down, the work is not ready to delegate; run it yourself.
4. What to clean up: processes to kill, `git bisect reset`, temp files.

Ask for any extra field you need back, such as the first bad commit or a measured number.

## Gate

One thing must be stated: the symptom, what the user sees, in the chat or in an issue the user names. "The CSV dates look wrong" passes. "Something is broken" does not. Ask for the symptom and stop. Nothing else is needed to start.

## Must know

Everything else you find first and ask second. One question per message, with your best guess as the default, and only when the sources below said nothing.

| Must know | Who finds it |
|---|---|
| The symptom | The user, or the issue they name. The gate. |
| Expected instead | Code, spec, or test. The user only if those disagree or are silent. |
| A repro | You build one. Ask for a log, screenshot, or steps only if you cannot. |
| Where it works and where it does not | CI, git log, deploy log. The user if those do not say. |
| Since when | Git log, deploy log. The user if unknown. |
| Perf only: metric, baseline, target | You measure metric and baseline. The target is the user's. |

## Steps

1. **Gate.** An issue named as the thing to triage (`#12` or its URL): read it first, `gh issue view <number-or-url> --json number,title,body,comments` (a URL as given, so an issue in another repo stays in its repo). Read the comments too; a later comment can change the symptom, the repro, or where it fails. That issue is the **origin**. Started from words, typed or sent by another skill: no origin, and an issue the words only mention is background, which you read and never write to. Then § Gate.

2. **Place it.** Answer "where does it work, where does it not" from the sources in the table. That gives the category in `categories.md`. The category sets what you look at and what the exit is.

3. **Cheap path first.** Fetch and read the code on the symptom's path: the handler, the helper, the callers, the test. A visible cause: confirm it with one probe (a command, a test, a log line) and go to step 6. Most bugs end here.

4. **Hard path.** Build a repro that runs in seconds and fails on the exact symptom. Shrink it until nothing left is optional. Then halve, per `method.md`: in time, in the data path, or across environments. Cut until one line, one value, or one setting flips the symptom.

5. **Stuck.** Halving cannot cut further: write a hypothesis with the one check that kills it, per `method.md` § Hypotheses, and run the check. Killed: go back to step 4 with what it taught you. Keep going while each check cuts the space. Stop only when the next check needs a thing only the user has: a log, the steps they took, access you lack. The exit is then Blocked. Skip steps 6, 7, 10, and 11. Do steps 8 and 9, then § Blocked, so the repo is clean and the findings are saved before you ask.

6. **Confirm.** One probe flips the symptom both ways, per `method.md` § Confirm. The cause is the line where the mistake is made, not where the symptom shows.

7. **Same mistake.** The confirmed cause is one place the mistake was made. Search for it elsewhere, per `method.md` § Same mistake. The report gets an `Also at:` line: each place found, as `file:line`, or `Also at: none found` with the search used. Then name the check that should have caught it before merge: a test, a lint or check script, a review rule, a walk, or a plan check, the one nearest the cause. The report gets a `Missed by:` line: that check and what it would have checked, or `Missed by: none, <why>` when no check could have caught it at a fair cost.

8. **Clean up.** Per `method.md` § Clean: every debug line, throwaway file, and changed setting goes, and `git status` is what it was.

9. **Report.** In chat, in this shape:

   ```
   Expected: <one line>
   Actual: <one line>
   Repro: <command or numbered steps>
   Cause: <file:line, one sentence why>          (perf: Hot spot: <where>, <n> of <total> ms; blocked: Not found yet. Need: <the one thing from the user>)
   Baseline: <the number, as benchmark.md § Write it down says>   (perf only)
   Target: <number and unit>                     (perf only, the user's)
   Category: <from categories.md>
   Evidence: <the probe, and what it showed>
   Also at: <file:line, one per place>, or none found, <the search used>   (blocked: no line)
   Missed by: <the check, and what it would check>, or none, <why>   (blocked: no line)
   ```

   When the category is local env, show the fix command in a code block and put it on the clipboard with `../../core/copy.sh`; on any other exit than 0, say `Clipboard copy skipped.` The user runs it. You do not change their machine. The same holds for the ops fix of live env and the data fix of data: name it in the report, the user does it.

10. **Decide or grill.** Sort each fix choice against § When grill fits. For any choice that fails all three tests, pick the fix yourself from the code, docs, and active ADRs (`../../core/adr/adrs.md`), and write it with its reason under `Decided:` right after the report, stating the behaviour after the fix so file-issue's readiness gate passes. If a settled choice adds a new term or meets `../../core/adr/adrs.md` § When to offer an ADR, draft its `## Docs to write` entry yourself (glossary entry in the repo's `CONTEXT.md` shape, ADR per `../../core/adr/adrs.md` § Template). If any choice passes at least one test, write the seed block in the same message after the report and any `Decided:` lines, and start the `grill` skill: `Open decisions:` holds only the choices that pass, and `Close out: text.` hands back doc entries for step 11. After `Grill done.`, or when no choice passes, go to step 11.

11. **File.** See first what there is to file:

    - Cause found: the ticket is the Exit of the category in `references/categories.md`: its type and its work, or nothing when the exit says so. A perf hot spot is a `perf` ticket. Only the code part of an exit is filed; the user's part stays in the report. The ticket's `## Context` carries the report's `Also at:` line, each place as a permalink per `../../core/github/issue-rules.md` § Written for a stranger, and `none found` with its search word for word, plus a `Decided:` bullet for each choice triage settled on its own, with its reason. The ticket's Done when holds one line that adds the check the `Missed by:` line names, as an observable outcome. `Missed by: none` adds no line, and neither does a check that is a test: an issue says nothing about tests, and the plan picks them. Carry the grill's settled decisions too, and every doc entry (from triage or a grill) under `## Docs to write`, per `../../core/github/issue-rules.md` § Docs to write.
    - Nothing to file: say why in one line and stop. The origin, if any, stays as it is. If step 10 produced doc entries, they are true now, so write them and open the docs PR per `../grill/SKILL.md` § Close out, no work, with `Refs #<origin>` when there is one.

    Then when to file it:

    - With an origin: in the same turn, with no question. The report and any `Decided:` lines are the agreement. file-issue rewrites the origin into the ticket, per `../../core/github/issue-rules.md` § Origin bug. No new issue, nothing closed.
    - With no origin: end the turn with ``Reply `file` for a ticket.``, under the report and any `Decided:` lines, or under the grill's settled list when step 10 ran one. Open no issue before that reply. Any other reply: answer it, then end with that line again. On `file`, file-issue opens a new ticket.

    To file, read `../file-issue/SKILL.md` and follow it. Its gate fails: show the gaps it lists, and stop. The report stays in chat.

## Blocked

File nothing. With an origin: add the report to it as one comment, `gh issue comment <number-or-url> --body-file <file>`, so the next triage starts from what you found. The issue stays a bug. Then ask the user for the one thing you need, and stop. The user gives it: start again at step 4, from the report.

## When grill fits

Run the grill skill only on choices where at least one of these holds, and pick the fix yourself for the rest (step 10):

1. People would notice the difference between the options, and the code, docs, or past decisions do not settle which one is right.
2. The choice affects who can see or change something, or could lose someone's data.
3. The choice is hard to undo later.

Two fixes of different size are not a reason by themselves. Perf fixes follow the same three tests; only the target stays the user's.

The seed block, verbatim, filled in: `Start the grill skill. Seed: <the report and any Decided lines>, origin <#n or none>. Open decisions: <only the choices that pass the test>. Close out: text. Then continue at step 11.` Wait for `Grill done.`

## Paid or slow checks

A check can cost money or time: a rented Sandbox, a long loop, a cloud run. Say the cost in one line, as `Renting a Linux Sandbox, about 30 min.`, and run it. Do not ask whether to run it, and never offer to file a ticket for later in place of the check. Give a rented Sandbox enough life for the whole job, so it does not end in the middle of one.

## Secrets

Logs, env dumps, and configs carry secrets. Redact before they enter the chat or an agent brief. Never paste a token, a key, or a signed URL.

## Examples

Sample runs of each case: `references/examples.md`. Read it when a step here is unclear.
