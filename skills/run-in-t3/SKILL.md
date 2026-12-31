---
name: run-in-t3
description: "Start issues or plain text in new T3 Code threads, each with the skill it needs. For an issue, named by number, URL, or words, the shared Router picks /triage, /grill, /ready-pr, /complete-task, or /ship and its effort from the skill the user names, or the issue's labels and PRs; an unlabeled issue gets a proposal and waits for a yes, written to the Label store as a label. A problem or an idea in plain text, or one this chat holds, starts /triage, /ship, or /grill at once, with no issue filed. Stops once the threads run. Use when the user asks to start issues, a problem, or an idea in new T3 Code threads."
disable-model-invocation: true
---

Paths in this skill are relative to its real folder: the one that holds this `SKILL.md`, after links are followed, as `realpath` prints it. Before you run or read one of them, put that real folder's absolute path in front of it.

The Router, `../../core/route/router.sh`, reads one issue and gives the step its thread runs, with the model and effort of that step's tier in your harness, or no step and the reason; its header lists its rows. `scripts/kickoff.sh` reads the issues, asks the Router for each, and builds each thread's line; you group the issues and start the threads with T3's tools. Every `kickoff.sh` call takes the repo as `<owner/repo>`. Exit 1, 2, 3, or 64 from it: show its `stop:` lines as they are, and stop. Nothing of that batch (step 1) started.

A **text** is a problem or an idea with no issue, in the user's words or held by this chat. It starts a thread as it is: this skill never files an issue to get a number.

## Steps

1. **Target.** Split the request into issues and texts. A number, a URL, or words that point at an issue this session made, read, or linked name an issue. Any other problem or idea is a text, one per problem: `triage that bug, and ship 3388` is one text and one issue. Nothing after the command means the issue the chat is about. Find the repo, and the issues, per `../../core/route/target.md` § Resolving the target from the session; a question about the repo holds the whole request. Steps 2 to 6 are for the issues; each text goes per § Texts.

   Threads launch in **batches**, steps 7 to 9 once per batch. No issue waits for an answer: one batch, the texts and the issues. Step 3 or 5 must wait: the texts are the first batch, launched and reported above the question, and the issues are the second, after the answer.

   Hold the user's words that group the issues, a skill they name for an issue ("triage it" is `triage`, "grill it" `grill`, "ready the PR" `ready-pr`), and any model, effort, ship mode ("review the plan first" is `review`, "ship it" `ready`, "ship and merge" `merge`), or thread name they give.
2. **Route.**

   ```bash
   scripts/kickoff.sh route <owner/repo> --harness <harness> [--model M] [--effort E] [--pick <n>=<skill>]... [--difficulty <n>=<level>]... <n>...
   ```

   `<harness>` is the one this chat runs in: `claude`, `codex`, or `antigravity`. Each thread runs there, but for small `/ship` work that the small-ship switch of `../../core/subagents/model-tiers.md` sends elsewhere. `--pick` is a skill the user named for that issue: it beats the labels. `--difficulty` is the level step 4 rated for that issue.

   It prints one JSON line per issue: `number`, `title`, `parent`, and the Router's `stage`, `step`, `stop`, `model`, `model_from`, `effort`, `effort_from`, `reason`, and `pr`, with `fallback`, `size`, and `tier` on a `ship` line, plus `rate: true` for a ticket with no Difficulty. Hold them.
3. **Propose.** Each line at stage `unlabeled` and with no step: read the issue (`gh issue view <n> --repo <owner/repo> --json number,title,body,comments`) and guess its route, and for `ship` its size and Difficulty, per `../../core/route/propose.md`. Run `route` again for those issues with `--answer <n>=<route>` and, for `ship`, `--size <n>=<size>` and `--difficulty <n>=<level>`, for the model and effort the thread would get. Post one list, and wait. No issue starts before the answer:

   ```
   Proposals. Answer in one reply: all yes, #n <skill>, #n yes, or skip #n.
   #<n> <title> · <what> · <size line> · <level> · <model> <effort> · <reason> · "<quote>"
   #<n> <title> · not sure: /<a> (<reason a>) or /<b> (<reason b>) · <size line> · "<quote>"
   ```

   `<what>` is `/<skill>`, `yours` for `task`, `close it` for `close`, or `Cut it with /file-epic` for `cut`. `<size line>` is the estimate line from `propose.md` § Size, `<level>` the Difficulty, and `<model> <effort>` from the `route` line; leave out each one the issue has not got, and the model for `task`, `close`, and `cut`. `<quote>` is at most 12 words from the issue that back the reason.

   Each yes, or a skill named for an issue: write it, and post the line it prints:

   ```bash
   scripts/kickoff.sh label <owner/repo> <n> <word> [--size <size>]
   ```

   A ship yes also writes its rating with the `rate` call of step 4; post its `lines`.

   A `#n ship` with no size: size it per `propose.md` § Size first. Then run `route` again with the same `--answer`, `--size`, and `--difficulty` for the answered issues, and pass them to `thread` in step 6 as well, so an issue whose label was not written still routes. A skip, `close`, `task`, or `cut` answer gets no thread: its report line is `skipped`, `close it`, `a task for you`, or `cut it with /file-epic`.
4. **Rate.** Each line with `rate: true`: rate it per `../../core/route/rate.md`, then write the rating:

   ```bash
   scripts/kickoff.sh rate <owner/repo> <n> --unknowns <answer> "<why>" --stakes <answer> "<why>"
   ```

   Post its `lines`, hold its `level`, and pass `--difficulty <n>=<level>` to `thread` in step 6. Not rated: pass none, and its report line adds ` · not rated: <why>`.
5. **Group.** Put the issues whose line has a step and no `stop` into threads, by the user's words. Only `/ship` threads take several issues; every other step gets one thread per issue. An epic's line has no step: the lines after it are its tickets. "The whole epic" is one `ship` thread named by the epic alone when each ticket line has step `ship` or stage `task`, `waiting`, or `done`. When any other ticket gets no thread, name the tickets with step `ship` instead: they go in one `ship` thread, as one PR.
   - No grouping words, and every issue routes to `ship`: one thread per issue.
   - Words that group `ship` issues, as "12 and 14 together": one thread for them, as one PR.
   - No grouping words, and the issues route to different steps: ask one question that lists each issue and its step, and wait. No issue starts before the answer.
   - Words that put issues of different steps in one thread, as "12 and 15 together" for a ticket and a bug: ask the same way, and wait.
   - "The rest one thread each" and the like: each issue no group names gets its own thread.

   An issue with no step, or with `stop` true, gets no thread: its report line gives the line's `reason`.
6. **Lines.** For each thread, before its batch launches:

   ```bash
   scripts/kickoff.sh thread <owner/repo> --harness <harness> [--heading H] [--mode M] [--model M] [--effort E] [--pick <n>=<skill>]... [--answer <n>=<word>]... [--size <n>=<size>]... [--difficulty <n>=<level>]... [--on <pr-n|pr-url|branch>] <step> <n>...
   ```

   A `ship` thread names all its tickets, or one epic alone; `--on` names the base of the ticket's PR: a PR number, a PR URL, or a branch name. Pass the `--pick`, `--answer`, `--size`, and `--difficulty` of the issues the thread counts: its own, or the epic's tickets. Pass `--mode` only to a `ship` thread. Hold each JSON line whole: step 7 starts the thread from it. A stop on any line starts no thread of its batch.
7. **Launch.** Follow `../../core/launch/launch-t3.md` steps 1 and 2 for every line first, then step 3 for each line, then step 4 once. A stop in steps 1 or 2 starts no thread of the batch. Hold each thread's `link`, and its note when the launch held one.
8. **Settle.** Follow `../../core/launch/settle-t3.md` and hold its last line for step 9.
9. **Report.** One line per thread, then one line per issue or text with no thread, then the last line from step 8, and stop:

   ```
   <thread_title> → <link> · <slash_command> · <model> <effort> (<effort_from>) · <reason>
   #<n> <title> · no thread, <why>
   <title> · no thread, <why>
   Archiving this chat. | Settling this chat. | Kept open: <why>
   ```

   `<link>` is the thread's `link` from step 7, as it is. `<model>` and `<effort>` are the ones the thread started on, the fallback's when launch-t3 took it. For a text, `<reason>` is yours in place of the line's: `you named it`, or `my guess: <why, in a few words>`, and a `/ship` adds `, size <size>`. A line whose launch held a note ends ` · <note>`. Each command now talks to the user in its own thread. Do not watch it, read its plan, or run `/build-in-cloud` from here.

## Texts

One thread per text.

1. **Skill.** The user names it, as in `triage this: …`: that one. Else guess per `../../core/route/propose.md` § Text. Two cases give no thread:
   - It is work only a person can do, or the user names `/ready-pr` or `/complete-task` for it. Its report line says `a task for you`, or `/ready-pr needs a PR or an issue`.
   - You cannot choose between two skills, or the text is too vague to act on, as in `something is off` or `triage something is off`. Ask in this chat the one question that settles it, as `What do you see, and where?`. The rest of the request does not wait: launch and report it above the question. The answer joins the text, and this step runs again.
2. **Write.** The new thread cannot see this chat. Put all it needs in a file, which step 4 sends word for word after the skill's name, in your scratch folder (`../../core/subagents/harness.md`, row Pick a scratch folder):

   ```
   <the problem or the work in full: what the user sees or wants, and where, in their words where they gave them; each decision, done line, and base branch this chat settled>

   Facts from the chat:
   - Proven: <fact>. <the command and what it printed, or the file:line>
   - Suspected: <fact>. <why>
   ```

   Proven means this chat ran it or read it; the rest is suspected. A chat with no facts about it: leave the block out. An issue or a PR it mentions goes in as a full URL, and a secret as a placeholder. Another skill the text names goes in without `$`, as `triage`, since T3 Code loads the last skill marked with `$`. A model, effort, ship mode, or thread name the user gave is a flag in step 4, not text.
3. **Size.** For `/ship` only, per `propose.md` § Size. With no issue, no label and no comment is written.
4. **Line.**

   ```bash
   scripts/kickoff.sh text <owner/repo> --harness <harness> --title <title> [--mode M] [--model M] [--effort E] [--size <size> --difficulty <level>] <step> <file>
   ```

   `<title>` is the thread name the user gave, else the text in a few words. `--mode`, `--size`, and `--difficulty` go only with `ship`, which needs `--size`. Hold the JSON line, in the shape of step 6, for its batch.

## Examples

Sample runs: `references/examples.md`. Read it when a step here is unclear.
