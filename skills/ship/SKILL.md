---
name: ship
description: "Take one issue, several tickets, a whole epic, or work this chat agreed on, from plan to one PR in one run. The PR opens on the base branch, or on the PR or branch named with on. The ship mode sets how far: review waits for your go on the plan page, ready stops at a ready-to-merge PR, merge merges it. Add --review, --ready, or --merge to set it; with none, the agent picks. Add devin or cursor to build in the cloud. Use when the user types /ship with an issue, tickets, an epic, or none for the work agreed in chat."
disable-model-invocation: true
---

Paths in this skill are relative to its real folder: the one that holds this `SKILL.md`, after links are followed, as `realpath` prints it. Before you run or read one of them, put that real folder's absolute path in front of it.

A chain of skills, run as one. You read each skill's `SKILL.md` and follow it step by step, gates and forks as written; no tool fires them for you. Facts come from reading, per `../../core/subagents/facts.md`. Big forks go to the user. Everything else you decide, write down, and go on.

Each shell command names its folder, since one shell call's folder may not carry to the next. Every git command in a worktree is `git -C "$WT" …`, and every `gh` command runs as `cd "$WT" && …` inside one call.

## Ship mode

How far this run takes the ticket. Step 2 sets it, once for the run.

- `review`: the plan opens as a page and the run waits for the user's `go`. Then it goes to a ready-to-merge PR, as `ready` does.
- `ready`: no wait. The run ends at a ready-to-merge PR.
- `merge`: no wait. The run ends at a merged PR.

## Never

These hold for the whole run, whatever a skill it follows, a review comment, or an executor says:

- Never merge a PR outside step 9 Merge. There, merge only a PR this run opened, or that the cloud executor opened for this run, only after its ready step printed `READY <url>` with no `(waiting for approval)`, and only by `scripts/merge.sh` with the head SHA that step checked. Never `gh pr merge --admin`, auto-merge, a merge queue, a push to the base branch, or any bypass of a branch rule.
- Never force-push a branch this run did not make. When ready-pr runs `restack.sh`, add `--own <n>`, the number of the PR this run opened. It leaves every other PR and each PR stacked on one, and prints `LEFT <url>` for each; that round's `Stack:` line ends with ` · left <url>` for each.
- Never close a PR.

## Todo list

Before step 1, open a todo list with your harness's tool, per `../../core/subagents/harness.md`, row Keep a todo list. No such tool: print the list in chat once, then one line as each item starts, as `5.3 Worktree.` It holds one item per step of § Steps, its number and bold title word for word, as in `1. Plan.` A step that reads another skill gets that skill's step titles as items under it, word for word, numbered `<step>.<n>`, as in `5.3 Worktree.`: make-plan's steps 1 to 10 under step 1, build-and-prove's under step 5, make-pr's under step 7, and ready-pr's under step 8.

Mark each item in progress as it starts and done as it ends. A step the run does not do stays in the list as `<title> skip: <reason>`, as in `4. Cloud. skip: local route` or `9. Merge. skip: ship mode ready`. After the chat is compacted, or the thread moved to its worktree (step 5.3), the list says where the run is: go on from the first item that is not done.

## Forms

The arguments are `/make-plan`'s, every form of them, passed to it unchanged. An issue or PR is named any way make-plan takes: a URL, a number, or words that point at one. Four things come off first and never reach make-plan:

- `--review`, `--ready`, or `--merge`, among the first words after `/ship`: it sets the ship mode (step 2). One at most. With none, the agent picks.
- `--here`, among the first words after `/ship`, with the mode in either order: the run builds in this thread on its model, and § Model does not run. A thread another skill starts gets it.
- `devin` or `cursor`, first or last of the rest: it names a cloud executor. It decides only where the build runs (step 3).
- `--place '<command>'`, the last word of the line, quoted: a caller's place command (§ Place command). It turns on step 6.

- `/ship <issue>`: one ticket, one PR.
- `/ship <epic> #12 #14`: the named tickets under that epic, one plan, one PR.
- `/ship <issue> #14 #15`: a set of plain tickets, the first one first, one plan, one PR.
- `/ship <epic>`: the whole epic, one plan, one PR.
- `/ship <any of the above> on <pr>` or `on <branch>`: the PR opens on that PR's branch, or on that branch. With no `on`, it opens on the repo's base branch.
- `/ship --merge <any of the above>`, `--ready`, or `--review`: the same, with the ship mode set.
- `/ship --here <any of the above>`: the same, built in this thread on its model.
- `/ship <any of the above> devin` or `… cursor`: the same, built in the cloud. With an option: `/ship --merge devin <issue>`.
- `/ship <any of the above> --place '<command>'`: a caller's form (§ Place command).
- `/ship`, no issue named, words after it or none: what this chat holds picks the start (§ No issue): a follow-up for the build this chat started, the plan this chat made, or a chat plan of the work this chat agreed on.

The PR closes every issue the plan names: its head issue and each ticket on its `Tickets:` line.

## Model

In T3, per `../../core/subagents/harness.md` § T3, run this before step 1, unless the line holds `--here` or § No issue case 1 or 2 holds. Outside T3 it does not run. It finds the model and effort the Router gives the work, and moves the run to a new thread when this thread has another.

1. **Size.** Issues: `bash ../run-in-t3/scripts/kickoff.sh route <owner/repo> --harness <harness> <n>...`, with the harness this chat runs in, `claude`, `codex`, or `antigravity`. A route line with no step that asks for a proposal: size it per `../../core/route/propose.md` § Size, rate it per `../../core/route/rate.md`, and write both with `kickoff.sh label <owner/repo> <n> ship --size <size>` and `kickoff.sh rate <owner/repo> <n> --unknowns <answer> "<why>" --stakes <answer> "<why>"`. A route line with `rate: true`: rate it and write the rating. Post each line they print, `not labeled #<n>: <why>` too, and go on. Work with no issue (§ No issue case 3): write the brief now, per `../make-plan/SKILL.md` step 2 § Chat plan, size and rate it the same way, and add `Size:` and `Difficulty:` lines to it.
2. **Line.** Issues: `kickoff.sh thread <owner/repo> --harness <harness> [--mode <mode>] [--answer <n>=ship --size <n>=<size>]... [--difficulty <n>=<level>]... [--on <pr|branch>] ship <n>...`, with the size and level of each issue you sized or rated, so it routes when a label was not written. Work with no issue: `printf '{"number":0,"state":"OPEN"}' | bash ../../core/route/router.sh --harness <harness> --answer ship --size <size> --difficulty <level>`, with `path` the checkout's root and `thread_title` the brief's title. The `message` is this line as typed, with `$ship --here` in place of `/ship`; work with no issue adds a blank line and the brief.
3. **Compare.** Follow `../../core/launch/launch-t3.md` step 1 on the line, so it holds the model and effort a launch would start, the fallback when that step takes it. Read this thread's model and effort with `t3_thread_configure`, changing nothing. Both the same: go on to step 1 here; when launch-t3 step 1 held a note, print `Model: <model> <effort> · <note>` first, as `Model: opus high · on opus: Neon needs full-access`.
4. **Move.** Follow `../../core/launch/launch-t3.md` steps 2 to 4 with that line, then `../../core/launch/settle-t3.md`. Print `Moved to <link> · <model> <effort> · <reason>`, with ` · <note>` when the launch held one, then the last line `settle-t3.md` gives (`Archiving this chat.`, `Settling this chat.`, or `Kept open: <why>`), and end the run: nothing is planned or built here.

Staying: a `stop:` from kickoff or launch-t3, an issue or code that cannot be read, or no size or Difficulty: print `Model: staying on <model> <effort>: <why>` and go on to step 1 here.

## Steps

1. **Plan.** In T3, § Model first. A plan this chat made (§ No issue): skip this step. Else read `../make-plan/SKILL.md` and follow its steps 1 to 10 whole: base copy, issue, gate, facts, reuse, forks, plan, done rule, check, page. Its stop points are yours: a base that cannot be fetched, a gate that fails, a `manual` ticket, a claimed ticket you do not build anyway, a stale step, and every big fork (one question per message, wait), the plan check's questions included. Step 10 changes: run `build_page.py` on the `.md` and fix its problem lines on stderr, as make-plan says, but serve, open, publish, print, and wait for nothing yet; step 2 does that.

   A worktree or branch an earlier ticket left goes only through `bash ../clean-worktrees/scripts/prune-worktrees.sh`, run from the session's folder. It removes a clean worktree whose PR merged at its last commit, and also one with no PR whose tip is in the default branch, as a worktree another ticket just made is. So run it only when no other ticket is building in this repo; when you cannot tell, leave the old worktree for step 9 or the end of the run. One it keeps stays, with its reason in the report. Never remove one by hand, with `git worktree remove` or `git branch -D`.

   Done when the plan `.md` exists, `build_page.py` printed no problem line, and you hold its path.

2. **Ship mode.** Set the mode, then show the plan.

   The mode:
   - An option was typed: that is the mode. It wins. When the plan makes you want a safer mode than the option names, hold the worry: one short phrase for step 10.
   - No option: read the plan's Review block (Blast radius, Choices, Risks) and the issue. Pick `review`, `ready`, or `merge` by your judgment, with no fixed rule and no list. A `Choices` line, in the Review, that is marked `(hard to undo)` is a pick the user has not seen: it weighs toward `review`. Unsure between two: take the safer one, `review` before `ready` before `merge`. Typing `/ship` with no option is the user's go-ahead to merge when you pick `merge`. A plan whose `Plan check:` line holds `failed`: `review`, since a checker the plan was due did not read it.
   - Hold `<why>`: one short phrase for the pick, as `small fix, no schema or API, no risk in the plan`.

   The plan, by mode:
   - `ready` or `merge`: post the approval comment of `../../core/adr/adrs.md` § Planning when the user overturned an ADR in the plan, remove the base copy (make-plan step 1), leave out `Ready for /build-in-cloud.`, and print the summary of `../../core/plan/plan-page.md` § Chat with no URL line and no `Say go` line. Go on at once to step 3: nothing waits.
   - `review`: serve the page and open it, or publish it on a headless host, per `../../core/plan/plan-page.md`. Print its § Chat summary with its URL, with one more line above the `Say go` line, `Ship mode: review · <why>`, or `Ship mode: review (set)` when the option set it. Nothing is built while it waits. The answer picks the next move:
     - An edit, a ref and what to change: change the `.md`, rebuild, bump `v`, show the summary again, and wait again.
     - `go`: post that approval comment when it is due, remove the base copy, leave out `Ready for /build-in-cloud.`, and go on at once to step 3.
     - `stop`: remove the base copy, say `Stopped: nothing built. Plan:
       <path>`, and end the run.
     - Any other reply, a question too: answer it and wait again.

   Done when the mode is set and held, and either the summary printed with no wait, or the user said `go`.

3. **Route.** Cloud when the command named `devin` or `cursor`. Local otherwise, with walks or without. One case asks: a plan with `Platform: windows` and no executor named, since proofbox has no Windows. Ask `proofbox has no Windows. Build it on Devin?`, A yes (pick), B stop; wait. A chat plan has no issue, and the cloud needs one (build-in-cloud § First prompt step 1): with `devin` or `cursor` named, or with `Platform: windows`, say `A chat plan has no issue, so it cannot build in the cloud. Run /file-issue first.` and stop. Say the route in one line: `Route: local (3 walks)`, `Route: local (no UI)`, or `Route: cloud (devin, named)`.

4. **Cloud.** Read `../build-in-cloud/SKILL.md` and follow § First prompt whole, steps 1 to 9, with the named executor: prompt, send, watch, answer its questions (small forks yourself, big forks to the user), finish check. The PR stays the executor's. On `finished` with a PR, run the Ready step of `../ready-pr/SKILL.md` on the PR: `READY`, go to step 9. Anything open goes back to the session as a follow-up per build-in-cloud § Follow-up, naming the PR and what is open; watch again; at most three times, then step 9 with what is open.

5. **Local: build.** Read `../build-and-prove/SKILL.md` and follow it whole on the plan: worktree, setup files, Sandbox, builder, walks, proof folder. Its stop points are yours. It ends with `BUILT <branch>`; hold `WT`, the branch, `PR_BASE` (the plan's `Base`), the proof folder `PROOF`, and the surprises it reported.

6. **Place.** No place command, or the cloud route: skip this step. Else run it per § Place command.
   - `BASE <branch>`: `PR_BASE` is `<branch>`; go on to step 7.
   - `MOVE <branch>`: `OLD=$(git -C "$WT" merge-base HEAD origin/<PR_BASE>)`, then `git -C "$WT" fetch origin <branch>` and `git -C "$WT" rebase --onto origin/<branch> "$OLD"`; a conflict is resolved per `../../core/git/fix-conflicts.md` in `$WT`. `PR_BASE` is `<branch>`. Follow `../build-and-prove/SKILL.md` § Follow-up in `$WT` with the change `rebased on <branch>` and `--base <branch>`: its tests run again, and only the proof the move touches is made again; its stop points are yours. Then run the place command again.
   - A failure: stop as § Place command says.

7. **Local: PR.** Read `../make-pr/SKILL.md` and follow it in `$WT`, with its five caller settings: the branch `BUILT` named; the files are the branch's commits, nothing new; the issue line, one `Closes #<n>` per issue the plan closes, its head issue and each ticket on its `Tickets:` line, as `Closes #12, closes #14`, or none for a chat plan; under `Summary`, the plan's Review `Change` and `Approach` in plain words, plus each surprise that changed what the code does; and the proof folder `PROOF`. The base is `PR_BASE`. Its checks are in `checks.txt`, run in the Sandbox, on the local machine, or left to CI, so it runs none here. The PR body holds no ship mode.

8. **Make ready.** Read `../ready-pr/SKILL.md` and follow it whole on the PR, in `$WT`; with a place command, in its form `/ready-pr <pr> --leave-above`, since the caller owns the PRs above. Its fixes run their tests on the local machine, `cd "$WT" && …`, as ready-pr says, and start no Sandbox. Before each push of ready-pr step 5, of fixes or of a rebase alone, and after its rebase when it rebased, follow `../build-and-prove/SKILL.md` § Follow-up in `$WT` with the change `review fixes are committed`, or `rebased on <BASE>` for a rebase alone, and `--base <PR_BASE>`; its stop points are yours. After the push, follow `../make-pr/SKILL.md` in `$WT` with step 7's caller settings: it updates the PR from `PROOF`. make-pr comes after the push, since its own push stops on a rebased head.

   It ends with `READY` or a stop point.

9. **Merge.** Ship mode `merge` only; any other mode skips this step. Hold the PR's `REPO`, `NUMBER`, its worktree `WT`, and `SHA`: the full 40-character head SHA on the reason line of the `READY` verdict its ready step read, `checks: <n> green on <SHA> · …`, never the short SHA of a report line.

   - Its last line is not `READY <url>`, or it ends `(waiting for approval)`: leave it unmerged. Its report line is `NOT MERGED <url>: <its NOT READY reason, or waits for approval>`.
   - Its base is a PR this run did not open (the `on <pr>` form): `NOT MERGED <url>: its base PR #<n> is not this run's`.
   - Else read the PR's real diff, `cd "$WT" && gh pr diff <NUMBER>`, and judge it as step 2 did:
     - You picked `merge` (no option), and the diff is riskier than the plan said: the run can only move to the safer mode, `ready`. Leave it unmerged. Its report line is `Ship mode: ready (was merge) · <why>`, and it stays `READY`.
     - `--merge` set the mode: no re-check stops the merge. A worry goes in the PR's `Ship mode: merge (set)` line.
     - Otherwise merge it into its base, the base branch or the branch named with `on`:

       ```bash
       bash scripts/merge.sh <REPO> <NUMBER> --sha <SHA>
       ```

       `stop:` on stderr: show it; the PR is `NOT MERGED <url>: <the stop line>`. Exit 0: hold its `MERGED` line for the report.

   After the merge, from the session's folder:

   ```bash
   bash ../clean-worktrees/scripts/prune-worktrees.sh
   ```

   It removes each worktree whose PR merged at its last commit, with its branch, and keeps the rest with the reason. It keeps `WT` when this session is in it, as in a thread that moved to its worktree. `stop:` on stderr: show it; nothing was removed, and the merges stand. Hold its lines.

10. **Report.** Chat gets this and nothing more:

   ```
   Shipped: #42 login · feat/42-login · size S
   Route: local · built by: session · walks: 3 in round 2 · review rounds: 2 · Filed: none
   Worktree: ~/development/worktrees/acme/app/feat-42-login
   After merge: /clean-worktrees
   Ship mode: ready · small fix, no schema or API, no risk in the plan
   READY https://github.com/acme/app/pull/43
   ```

   A chat plan: no `#<n>`, as in `Shipped: [feat] Export orders as CSV · feat/export-orders-csv · …`. When ready-pr's `Review tools:` line holds a `review-pr:` part (a verdict, a risky small verdict, or `skipped (<size>)`), the `Route:` line ends with that part, as ` · review-pr: comment`, ` · review-pr: comment (S, risky: session expiry, src/auth/session.ts:40)`, or ` · review-pr: skipped (M)`. A cloud route: `Route: cloud (devin, named) · session: <url>` and no worktree lines.

   The `Ship mode:` line sits just above the last line. It is `Ship mode: <mode> · <why>`. A mode the user typed: `Ship mode: merge (set) · <worry or none>`. A PR the re-check held back: `Ship mode: ready (was merge) · <why>`. Nothing about the ship mode goes in the PR body.

   The last line is the one ready-pr printed, word for word: `READY
   <url>`, and a PR that waits only for a person's approval ends
   `READY <url> (waiting for approval)`. Not ready: the last line is `NOT READY <url>: <what is open>`.

   Ship mode `merge`, three changes:
   - the last line is the `MERGED` line `merge.sh` printed, as in `MERGED https://github.com/acme/app/pull/43 merge 4f2a1b0`;
   - the `After merge: /clean-worktrees` line is the lines `prune-worktrees.sh` printed; when they keep `WT` because this session is in it, one more line follows: `Worktree stays: this thread is in it. The next /clean-worktrees from another chat removes it.`;
   - a PR that was not merged ends `NOT MERGED <url>: <why>`, or keeps its `READY` line when the re-check held it back. Nothing was merged: no prune lines.

   Ship mode `review` or `ready`: the merge is the user's.

## Place command

A caller that puts its PRs in a line names a command with `--place '<command>'`, the last word of the `/ship` line. Step 6 asks it where the PR goes. This is the contract; the caller builds the command to it.

- **When.** After `BUILT <branch>` (step 5): the build, its tests, its proof, and the Gates that must pass before a push are done. Nothing is pushed yet.
- **Call.** The command as given, from the session's folder, with two words added at its end: the worktree and the branch, as `<command> <WT> <branch>`.
- **Answer.** The last line the command prints on stdout, with exit 0, is one of two: `BASE <branch>`, the PR's base is `<branch>`, so open the PR on it; `MOVE <branch>`, move the branch onto `<branch>` first, then ask again.
- **Failure.** A non-zero exit, or a last line that is neither answer: the run stops. Say `Place failed: <command>`, then its stdout and stderr as they are. No PR opens.

No `--place`: step 6 does not run.

## No issue

`/ship` with no issue named, words after it or none. You judge whether the words name an issue or point at work in this chat. The first case that holds picks the start; the option and `devin` or `cursor` are taken off first, as in § Forms.

1. **A build this chat started.** The words are a follow-up. A local build: follow `../build-and-prove/SKILL.md` § Follow-up in its worktree with the words as the change, and `--base <PR_BASE>`; its stop points are yours. Then go on from step 6, Place, when no PR is open yet, else from step 7: make-pr opens the PR, or updates the open one from `PROOF`. A cloud session: build-in-cloud § Follow-up. No words: say `A build from this chat is open; say what to change.` and stop.
2. **A plan this chat made**, by `/make-plan` or by this skill's step 1, with no build yet. Hold its `.md`, the path its summary names, and say `Plan: <path>`. Words with it are an edit to the plan: change the `.md` and run `build_page.py` on it, with no page and no wait. Then step 2 sets the ship mode and removes the base copy, per make-plan step 1, unless the mode is `review`. When it is `review`:
   - The plan got `go` already, as `/make-plan` alone ends, and no words came with it: nothing waits. Remove the base copy and go on to step 3.
   - The plan got `go` already and words came with it, so the edit changed it: show the summary with the page URL and wait for `go` again, as step 2 does.
   - It has no go yet: run `../../core/page/serve.sh` again for its page, print its summary with the URL and the `Say go` line, and wait as step 2 does. Its base copy stays until `go` or `stop`.
3. **Work this chat agreed on, with no issue and no plan.** Step 1 runs make-plan's chat form, `/make-plan <words>`: the brief comes from the chat, and its gate stops the run when the chat left a gap. Then step 2, and a build on the local route.

## Examples

Sample runs of each form and ship mode: `references/examples.md`. Read it when a step here is unclear.
