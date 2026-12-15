---
name: run-in-t3
description: "Start issues or plain text in new T3 Code threads, each with the skill it needs. For an issue, named by number, URL, or words, the shared Router picks /triage, /grill, /ready-pr, /complete-task, or /ship and its effort from the skill the user names, or the issue's labels and PRs; an unlabeled issue gets a proposal and waits for a yes, written to the Label store as a label. A problem or an idea in plain text, or one this chat holds, starts /triage, /ship, or /grill at once, with no issue filed. Stops once the threads run. Use when the user asks to start issues, a problem, or an idea in new T3 Code threads."
disable-model-invocation: true
---

Paths in this skill are relative to its real folder: the one that holds this `SKILL.md`, after links are followed, as `realpath` prints it. Before you run or read one of them, put that real folder's absolute path in front of it.

The Router, `../../core/route/router.sh`, reads one issue and gives the step its thread runs and the effort, or no step and the reason; its header lists its rows. `scripts/kickoff.sh` reads the issues, asks the Router for each, and builds each thread's line; you group the issues and start the threads with T3's tools. Every `kickoff.sh` call takes the repo as `<owner/repo>`. Exit 1, 2, 3, or 64 from it: show its `stop:` lines as they are, and stop. Nothing of that batch (step 1) started.

A **text** is a problem or an idea with no issue, in the user's words or held by this chat. It starts a thread as it is: this skill never files an issue to get a number.

## Steps

1. **Target.** Split the request into issues and texts. A number, a URL, or words that point at an issue this session made, read, or linked name an issue. Any other problem or idea is a text, one per problem: `triage that bug, and ship 3388` is one text and one issue. Nothing after the command means the issue the chat is about. Find the repo, and the issues, per `../../core/route/target.md` § Resolving the target from the session; a question about the repo holds the whole request. Steps 2 to 6 are for the issues; each text goes per § Texts.

   Threads launch in **batches**, steps 7 to 9 once per batch. No issue waits for an answer: one batch, the texts and the issues. Step 3 or 5 must wait: the texts are the first batch, launched and reported above the question, and the issues are the second, after the answer.

   Hold the user's words that group the issues, a skill they name for an issue ("triage it" is `triage`, "grill it" `grill`, "ready the PR" `ready-pr`), and any model, effort, ship mode ("review the plan first" is `review`, "ship it" `ready`, "ship and merge" `merge`), or thread name they give.
2. **Route.**

   ```bash
   scripts/kickoff.sh route <owner/repo> [--model M] [--effort E] [--pick <n>=<skill>]... [--difficulty <n>=<level>]... <n>...
   ```

   `--pick` is a skill the user named for that issue: it beats the labels. `--difficulty` is the level step 4 rated for that issue.

   It prints one JSON line per issue: `number`, `title`, `parent`, and the Router's `stage`, `step`, `stop`, `model`, `model_from`, `effort`, `effort_from`, `reason`, and `pr`, with `fallback` and `size` on a `ship` line, plus `rate: true` for a ticket with no Difficulty. Hold them.
3. **Propose.** Each line at stage `unlabeled` and with no step: read the issue (`gh issue view <n> --repo <owner/repo> --json number,title,body,comments`) and guess its route and size per `../../core/route/propose.md`; a `ship` also gets its Difficulty, per `../../core/github/issue-rules.md` § Difficulty, from what this step read. Run `route` again for those issues with `--answer <n>=<route>` and, for `ship`, `--size <n>=<size>` and `--difficulty <n>=<level>`, for the model and effort the thread would get. Post one list, and wait. No issue starts before the answer:

   ```
   Proposals. Answer in one reply: all yes, #n <skill>, #n yes, or skip #n.
   #<n> <title> · <what> · <size line> · <level> · <model> <effort> · <reason> · "<quote>"
   #<n> <title> · not sure: /<a> (<reason a>) or /<b> (<reason b>) · <size line> · "<quote>"
   ```

   `<what>` is `/<skill>`, `yours` for `task`, `close it` for `close`, or `Cut it with /file-epic` for `cut`. `<size line>` is the estimate line from `propose.md` § Size; no size, leave it out. `<level>` is the Difficulty; none, leave it out. `<model> <effort>` is from the `route` line; leave it out for `task`, `close`, and `cut`. `<quote>` is at most 12 words from the issue that back the reason.

   Each yes, or a skill named for an issue: write it, and post the line it prints:

   ```bash
   scripts/kickoff.sh label <owner/repo> <n> <word> [--size <size>]
   ```

   A ship yes also writes its rating, `scripts/kickoff.sh rate <owner/repo> <n> --unknowns <answer> "<why>" --stakes <answer> "<why>"`; post its `lines`.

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
   scripts/kickoff.sh thread <owner/repo> [--heading H] [--mode M] [--model M] [--effort E] [--pick <n>=<skill>]... [--answer <n>=<word>]... [--size <n>=<size>]... [--difficulty <n>=<level>]... [--on <pr-n|pr-url|branch>] <step> <n>...
   ```

   A `ship` thread names all its tickets, or one epic alone; `--on` names the base of the ticket's PR: a PR number, a PR URL, or a branch name. Pass the `--pick`, `--answer`, `--size`, and `--difficulty` of the issues the thread counts: its own, or the epic's tickets. Pass `--mode` only to a `ship` thread. Hold each JSON line: `step`, `model`, `model_from`, `effort`, `effort_from`, `reason`, `path`, `slash_command`, `message`, `thread_title`, `project`, and `fallback`. A stop on any line starts no thread of its batch.
7. **Launch.** Follow `../../core/launch/launch-t3.md` steps 1 and 2 for every line first, then step 3 for each line, then step 4 once. A stop in steps 1 or 2 starts no thread of the batch. Hold each thread's `link`, and its note when the launch held one.
8. **Settle.** Settle this chat when nothing is left in it. Judge by reading the chat; no fixed words. Something is left when any of these holds:
   - No new thread started, or one the user asked for failed to start.
   - A question or a choice still waits for the user. An optional offer the user passed over, as "want me to also...?", does not count.
   - An issue or text in the report needs something from the user: `a task for you`, `close it`, or `cut it with /file-epic`. One the user skipped does not count.
   - The chat has unfinished work: something the user asked for, edits this chat made and did not commit, this chat's own PR that is not merged, or a background job.
   - The user said to keep the chat open, or you cannot tell whether anything is left.

   Nothing left: `t3_thread_organize` with `action: settle` and no `threadId`, now, before the report: T3 settles this thread when the turn ends, so the report still shows. The report's last line is `Settling this chat.` Something left, or the call fails: the last line is `Kept open: <why>`, as `Kept open: PR #80 is not merged`. The threads from step 7 keep running either way.
9. **Report.** One line per thread, then one line per issue or text with no thread, then the last line from step 8, and stop:

   ```
   <thread_title> → <link> · <slash_command> · <model> <effort> (<effort_from>) · <reason>
   #<n> <title> · no thread, <why>
   <title> · no thread, <why>
   Settling this chat. | Kept open: <why>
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
3. **Size.** For `/ship` only: read the code to size it per `propose.md` § Size, with its Difficulty from the same facts. With no issue, no label and no comment is written.
4. **Line.**

   ```bash
   scripts/kickoff.sh text <owner/repo> --title <title> [--mode M] [--model M] [--effort E] [--size <size> --difficulty <level>] <step> <file>
   ```

   `<title>` is the thread name the user gave, else the text in a few words. `--mode`, `--size`, and `--difficulty` go only with `ship`, which needs `--size`. Hold the JSON line, in the shape of step 6, for its batch.

## Examples

**User:** `/run-in-t3 https://github.com/acme/shop/issues/42`, in a T3 chat; #42 is `size/S` and `difficulty/easy`.

`kickoff.sh route acme/shop 42` gives step `ship`, model `gemini-4-neon`, effort `medium`, and fallback `opus` at `medium`. `kickoff.sh thread acme/shop ship 42` gives `message` `$ship --here #42`. T3's model list holds `gemini-4-neon` under Antigravity, with effort option `thought_level`, and the project with that `workspaceRoot` is found. One thread launch, and its first turn still runs after the wait. Nothing is left in the chat, so settle it. Say `#42 Export orders as CSV → [#42 Export orders as CSV](t3-thread://v1/…) · /ship · gemini-4-neon medium (default) · size S`, then `Settling this chat.` Stop.

**User:** `/run-in-t3 42`, in a T3 chat that opened PR #80, which is not merged yet.

The thread starts as above. The chat's own PR is unfinished work, so do not settle. The report's last line is `Kept open: PR #80 is not merged`. Stop.

**User:** `/run-in-t3 12 and 14 together, 15 alone`; #12 is `size/S` and `difficulty/easy`, #14 `size/M` and `difficulty/medium`, #15 `bug`.

`route` gives #12 and #14 `ship`, #15 `triage`. The words group the two tickets and give #15 its own thread: `thread acme/shop ship 12 14` gives `message` `$ship --here #12 #14`, model `gemini-4-neon`, effort `medium`, fallback `opus` at `high`, reason `size M of 2 tickets`; `thread acme/shop triage 15` gives `$triage #15` at `high`. With no words after `12 14 15`, ask first: two steps.

**User:** `/run-in-t3 44, triage it`; #44 is `size/S`.

`route acme/shop --pick 44=triage 44` gives step `triage`, effort `high`, reason `you picked /triage`. `thread acme/shop --pick 44=triage triage 44` gives `$triage #44`. With no pick, the size label gives `/ship`.

**User:** `/run-in-t3 16`; #16 has no label, and its body says the export button does nothing.

`route` gives stage `unlabeled`. The body names something broken today, so the guess is `triage`. `route acme/shop --answer 16=triage 16` gives effort `high`. Post `Proposals. …` and `#16 Export button · /triage · opus high · broken today · "clicking Export does nothing"`, and wait. The user says `all yes`: `kickoff.sh label acme/shop 16 triage` writes `bug` to the Label store and prints `labeled #16 bug`, and `route` now gives step `triage` from the label.

**User:** `/run-in-t3 42 with sonnet xhigh`, in a session about acme/shop.

Pass `--model sonnet --effort xhigh` to `route` and to `thread`. The step still comes from the Router. `sonnet` maps to the first `claude-sonnet-` id.

**User:** `/run-in-t3 42`, in a terminal outside T3 Code.

The script says `stop: not inside T3 Code`. Show it. Stop. Nothing started.

**User:** `/run-in-t3 42` for a repo whose checkout is not a T3 project yet.

`thread` adds it and says `project` `added`. Step 6 finds the new project.

**User:** `what would /run-in-t3 do for issue 70?`

Run only `kickoff.sh route`, which writes nothing, and answer from its line: the step, the effort, and the reason. Run no `thread` and start nothing.

**User:** `/run-in-t3 the export button does nothing when I click it`, in a session about acme/shop that has not looked at it yet.

No issue and no skill named; something is broken today, so the guess is `triage`. Write the user's sentence to the file, with no facts block. `kickoff.sh text acme/shop --title "Export button does nothing" triage <file>` gives `message` `$triage the export button does nothing when I click it`, model `opus`, effort `high`. Launch, and say `Export button does nothing → [Export button does nothing](t3-thread://v1/…) · /triage · opus high (default) · my guess: broken today`, then `Settling this chat.` Stop.

**User:** `/run-in-t3 triage that bug, and ship 3388`; this chat saw `pnpm test export` fail, and #3388 is `size/S` and `difficulty/easy`.

One text and one issue, and no question: one batch. The file says what fails and where, then `- Proven: the export test fails on createdAt. pnpm test export printed 1718000000000` and `- Suspected: src/orders/export.ts:57 skips formatDate. Read, not run`. `kickoff.sh text` gives the `/triage` line, `kickoff.sh thread acme/shop ship 3388` the other. Two launches, two report lines; the text's reason is `you named it`. With #3388 unlabeled, the `/triage` thread starts and is reported first, with `Kept open: #3388 waits for your yes` last, then the Proposal for #3388 waits for a yes.

**User:** `/run-in-t3 do the CSV change we agreed on`, after a chat that settled it with no issue.

It passes the readiness gate, so the guess is `ship`. The file holds what the chat agreed on, with each done line. The code it touches gives `S: about 20 lines, 2 files` and `easy`: `kickoff.sh text acme/shop --title "Export orders as CSV" --size S --difficulty easy ship <file>` gives `gemini-4-neon` at `medium`, with fallback `opus` at `medium`. The reason is `my guess: decided, size S`.

**User:** `/run-in-t3 something is off`

Too vague to act on. Ask `What do you see, and where?` Start nothing.
