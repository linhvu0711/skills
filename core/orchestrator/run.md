# Run steps

The steps a set skill shares. Each set skill, ship-set and ship-stack, reads this file whole and follows it, with its own name as `<set-skill>`. Paths in this file are relative to its own folder, after links are followed.

This thread is the orchestrator. A script, `orchestrate.sh`, owns the run's state file, decides what to start, and runs the watcher: a background loop that checks every few minutes with no chat turn and sends this thread `$<set-skill> check` only when you must act. You start each thread with T3's tools, snooze this thread, and report. Every `orchestrate.sh` call takes the repo as `<owner/repo>`, from `gh repo view --json nameWithOwner` in this thread's folder, then `--thread <lead>`, this thread's id from § Start step 2. Each call acts on the run this thread leads; in a thread that leads no run, it stops with a line that lists the live runs. Exit 1 from it: the last stderr line starts with `stop:`; show it as is, and that command ends there. Exit 64: a wrong command line, the usage after the `stop:` line; fix the call.

## Never

These hold for every set skill; each adds its own.

- Each thread the orchestrator starts is the user's from its first turn: leave it to them, but for a finished one § Settle settles (`../../docs/adr/0003-the-orchestrator-only-starts-threads.md`). It gets one kind of message, the `$ready-pr --here` line the skill's § Never names, which the watcher sends. A thread with a fallback whose first turn fails at once is archived and started once more on that fallback, per `../launch/launch-t3.md` step 4. One that failed later, or ended with no new stage, waits for the user's `restart #n`.
- The orchestrator builds nothing and merges nothing. Its own GitHub writes are the labels of § Rate and § Commands, and the epic close of § Close.

## Start

`/<set-skill> <set>`, in a T3 Code thread.

1. **Set.** Turn the user's words into issue words, once: `n` for an issue in this repo, `owner/repo#n` for one in another repo, per `../route/target.md` § Resolving the target from the session, steps 1 and 2. A list stays a list; an epic is its number; a rule is a search, as `assigned to me` is `gh issue list --assignee @me --state open --json number`. Name the set in a few words: `#12 #14`, `epic #70 Order export`, `assigned to me`.
2. **Thread.** `t3_thread_update` with `action: rename`, no `threadId`, `title: 🧭 <name>`. Then `t3_thread_list`, and hold its `currentThreadId` as `<lead>`: the id of this thread, the one that called it. Then `t3_environment_read`, and hold its `environmentId`: the board's thread links need it, and no `t3` command prints it.
3. **Run.**

   ```bash
   orchestrate.sh start <owner/repo> --thread <lead> --skill <set-skill> --name "<name>" --env <environmentId> --harness <harness> <issue>...
   ```

   `<harness>` is the one this chat runs in: `claude`, `codex`, or `antigravity`. The run starts its threads there.

   Its stops: `not inside T3 Code`, `this thread leads the live Run <link>` (show the link: start the new run in another thread), `<name> has no open issue`, and the checkout resolver's.
4. **Watcher.** `orchestrate.sh watch <owner/repo> --thread <lead>`. A stop from it: post its line; the run has no checks until `resume`.
5. **Board, show, and start.** Serve the board from the run folder, `run` in step 3's JSON line:

   ```bash
   ../page/serve.sh <run> board.html
   ```

   Post `Board: <the URL it prints>`, and open that URL in the user's browser: `open "<url>"` on macOS, `xdg-open "<url>"` on Linux. A stop from serve.sh: post its line; the run goes on without the board. Then run § Check at once. Its issue lines are the resolved set. Then snooze this thread, per § Snooze.

## Check

`/<set-skill> check` (the watcher's prompt), and `check now`.

```bash
orchestrate.sh check <owner/repo> --thread <lead>
```

Exit 1: post the `stop:` line in this thread as it is. One that says `You must act` gets one more line: what the user can do, from its reason (`gh auth login`, wait out the rate limit, check the network, or open T3 Code). Nothing started.

Exit 0: one JSON line. For the items of `starts`, in order:

1. Follow `../launch/launch-t3.md` steps 1 to 3 with each item as its line, then its step 4 once for them all. Its stop lines end that item only.
2. Record it: `orchestrate.sh started <owner/repo> --thread <lead> <ref> <stage> <threadId> "<link>"`, with `<ref>` and `<stage>` from the item, and ` --model <model> --effort <effort>` added when launch-t3 started it on its fallback. Not started: `--failed "<the stop line>"` in place of the thread and its link.

Then § Settle, for each item of `settles`. When `rate` is not empty: § Rate, then this check once more, its `starts` launched as above.

Then post, by what ran the check:

- The watcher's prompt, `/<set-skill> check`, and the line's `changed` is `false`: post only the issues that hold `"wake": true`. With none, post nothing at all, not even a line that says nothing changed. Snooze, per § Snooze, and the turn ends there.
- The watcher's prompt, and `changed` is `true`: post the lines below only for the issues whose `changed` is `true` or that hold `"wake": true`.
- Any other way in (start, resume, `check now`, `add`, `restart`, the answers): post the lines below for every issue.

One line per issue, set order. An issue's `ref` is `owner/repo#n`; its label is `#n` in this repo and `repo#n` in another, as each issue's `label` reads:

```
<label> <title> · <stage> · <action>
```

`<action>` is the issue's `action`: the words its board card shows, from the one rule for who acts next. Add ` · ` and the thread's link when the issue has a thread: its `link`, or the link you recorded with `started` this turn, then ` · ` and launch-t3's note when this turn's launch held one. Add ` · ` and the issue's `why` when its `claim` is `failed`. A start you recorded `--failed` this turn reads `Launch failed: say restart <label> · <why>`. Lead with `Joined:` and the label of each `joined` ref when `joined` is not empty, and with `Paused.` when `status` is `paused`. `"done": true`: the skill's § Done. `judge`, `catch_up`, or `left` not empty: the skill's own section for it. `propose` not empty: § Propose, after these lines. `settles` not empty: one line per item, after the issue lines, per § Settle.

## Settle

Each item of `settles` is a /grill or /triage thread that finished or failed, is not settled, and whose issue moved to a new stage. For each, in order:

1. **Read.** `status` is `failed`: the problem is `thread failed`; go to step 3. Else `"$(bash ../subagents/t3-cli.sh)" thread show <thread> --messages 5 --json`: its latest messages. `t3_thread_read` starts at the first message, so it misses the last turn.
2. **Judge.** A problem is anything that still needs the user: a question or a choice left for them, an error or a `stop:` line the thread did not get past, work it says it left undone, or a step it asks the user to do. Judge by reading; no fixed words.
3. **Act.** No problem: `t3_thread_organize` with `action: settle` and the thread as `threadId`, then `orchestrate.sh settled <owner/repo> --thread <lead> <thread> <run>`. A problem, or the settle failed: `orchestrate.sh settled <owner/repo> --thread <lead> <thread> <run> --kept "<why in a few words>"`.

Post one line per item:

```
<label> /<command> thread <link> · settled
<label> /<command> thread <link> · kept open: <why>
```

A kept thread stays in the user's thread list, which is the signal, so it does not unsnooze this thread. It is judged again only after a new turn in it.

## Rate

Each item of `rate` is a ticket to ship with no Difficulty; its start waits for the rating. Rate them all per `../route/rate.md`, then for each:

```bash
orchestrate.sh rated <owner/repo> --thread <lead> <ref> --unknowns <answer> "<why>" --stakes <answer> "<why>"
orchestrate.sh rated <owner/repo> --thread <lead> <ref> --failed "<why>"
```

The second form is for a ticket not rated. Post each line it prints: `labeled #n difficulty/<level>`, `not labeled #n: <why>`, `not commented #n: <why>`, or `not rated #n: <why>`. The ticket starts at the next check either way.

## Snooze

A snoozed thread leaves the user's thread list until it wakes, so the user sees the board, not this thread. T3 unsnoozes it when the user sends a message. Every turn in this thread ends with the first case below that holds, before you post: the watcher's checks, § Start, § Resume, the commands, and any talk with the user.

- The talk is still open: this turn asks the user a question or leaves a choice for them, or the user is partway through a request across turns. For example, "#72 can be archived, or kept for later. Which?" is open. `t3_thread_organize` with `action: unsnooze`, no `threadId`. This holds in a done run too, so the user sees the question.
- The run is done: the last check this thread ran printed `"done": true`, in this turn or an earlier one. A new run's first check ends this case. `t3_thread_organize` with `action: unsnooze`, no `threadId`, and never settle this thread: it stays at the top of the user's thread list. Every later turn unsnoozes it too.
- The run needs the user: a `stop:` line, an issue at `unlabeled` with no `answer` (a proposal to make or one not answered yet), an issue whose `claim` is `failed`, a start recorded `--failed`, or an issue of the last check that holds `"wake": true`. Each waits on words said only in this thread, so a later turn with none of them new still keeps it in view. Unsnooze, as above.
- Any other turn: `t3_thread_organize` with `action: snooze`, no `threadId`, and `snoozedUntil` 24 hours from now, in UTC ISO form. A request done and reported in full is such a turn.

## Propose

The refs in `propose` are unlabeled issues with no proposal yet. For each, in order, with `<n>` its number and `<label>` its label:

1. **Read.** `gh issue view <n> --repo <the ref's owner/repo> --json number,title,body,comments`.
2. **Route and size.** Per `../route/propose.md`. A read that fails: the route is `unsure`, and the line is `<label> · not sure: could not read <label>: <gh's last stderr line>`.
3. **Record.** `orchestrate.sh proposed <owner/repo> --thread <lead> <ref> <route>`, with `<route>` one of `grill`, `triage`, `ship`, `ready-pr`, `task`, `close`, `cut`, or `unsure`, plus `--size <size>` when step 2 gave one, and for a `ship` `--unknowns <answer> "<why>" --stakes <answer> "<why>"`. It prints one JSON line: the `model` and `effort` the thread would get, from the same Router the launch asks, or both `null` with a `why`.

Then post one list:

```
Proposals. Answer in one reply: all yes, <label> <skill>, <label> yes, or skip <label>.
<label> <title> · <what> · <size line> · <level> · <model> <effort> · <reason> · "<quote>"
<label> <title> · not sure: /<a> (<reason a>) or /<b> (<reason b>) · <size line> · "<quote>"
```

`<what>` is `/<skill>`, `yours` for `task`, `close it` for `close`, or `Cut it with /file-epic` for `cut`, as `#42 Export orders · Cut it with /file-epic`. `<size line>` is step 2's estimate line; no size, leave it out. `<level>` is step 3's `difficulty`; none, leave it out. `<model> <effort>` is from step 3's line, as `claude-opus-5-6 medium`; `null`: `no model: <why>`; `task`, `close`, or `cut`: leave it out. `<quote>` is at most 12 words from the issue that back the reason.

## Commands

A live run takes these, said in this thread. Each runs one `orchestrate.sh` call, posts one line, and changes no other run state; `add` and the answers then run § Check. The turn ends per § Snooze. Below, `#n` stands for any issue word: `#n` in this repo, `repo#n`, or `owner/repo#n`, and `<n>` passes that word to `orchestrate.sh` in single quotes, as `'#12'`: a bare `#` starts a shell comment and drops the rest.

- `check now`: § Check.
- `check every <n> min`: `timer <owner/repo> --thread <lead> --every <n>`. The watcher reads it before its next wait.
- `pause`: `timer <owner/repo> --thread <lead> pause`, which ends the watcher. Running threads go on.
- `resume`: `timer <owner/repo> --thread <lead> resume`, `watch <owner/repo> --thread <lead>`, then § Check.
- `stop`: `timer <owner/repo> --thread <lead> stop`, which ends the watcher. The state file stays for `/<set-skill> resume`.
- `add #n ...`: `change <owner/repo> --thread <lead> add <n>...`, then § Check, so a new unlabeled issue gets its proposal.
- `remove #n ...`: `change <owner/repo> --thread <lead> remove <n>...`. A removed issue's thread runs on.
- `restart #n`: `change <owner/repo> --thread <lead> restart <n>`, then § Check.
- `resume #n` on an issue at stage `waiting`: `python3 ../github/label_store.py remove <the issue's owner/repo> <number> waiting`, then `change <owner/repo> --thread <lead> restart <n>`, then § Check, so a new ready thread starts when the task turn is free. A restart that stops with `has no thread to restart` is fine: go on.
- `skip #n` on an issue at stage `task`: `change <owner/repo> --thread <lead> remove <n>`, then § Check, so the next task takes the task turn. Its thread runs on.
- Answers to § Propose: `all yes`, `all skip`, `#n yes`, `#n <skill>`, `skip #n`, many in one reply. One `change <owner/repo> --thread <lead> answer <n>|all <word>` per part, the per-issue parts first, so `all` fills only the rest; then § Check. Post each line the answer prints: `labeled #n <label>`, with `, took off <old label>` when a changed answer swapped its label; `took <label> off #n`; or `not labeled #n: <why>`, after which the thread still starts. A ship answer on a rated proposal also posts the rating's lines, as § Rate does. `#n ship` on a proposal with no size: size it per `../route/propose.md` § Size first, then `change <owner/repo> --thread <lead> answer <n> ship --size <size>`. The words are `yes`, `skip`, `grill`, `triage`, `ready-pr`, `task`, `close`, and `cut`; `ship`, `ship review`, `ship ready`, or `ship merge` is `ship`, and a ship mode also runs `change <owner/repo> --thread <lead> ship review|ready|merge <n>`, so the issue ships the way the user said, whatever the run's default. A new answer reaches an issue whose thread started only after `restart #n`.
- `ship review #n`, `ship ready #n`, `ship merge #n`, or the same with `all` (also `ship --merge #n`): `change <owner/repo> --thread <lead> ship review|ready|merge <n>|all`. Only issues whose ticket thread has not started take it. With no ship mode set, the `/ship` thread picks it.
- `#n with <model> <effort>`, `all with <model> <effort>`, either part alone: `change <owner/repo> --thread <lead> use <n>|all --model <model> --effort <effort>`. It wins over the model and effort a proposal named.

## Close

The end of a run whose work is merged; the skill says when.

1. **Epics.** `orchestrate.sh close-epics <owner/repo> --thread <lead>`, and post its lines as they are, one per epic of the run that was still open. It closes each on GitHub as completed, since every sub-issue is closed. A `not closed` line leaves that epic open; go on.
2. **Main checkouts.** `orchestrate.sh sync <owner/repo> --thread <lead>`, and post its lines as they are, one per repo the run worked in. It fast-forwards the default branch of each main checkout to origin's, so step 3 judges by the merged work. A `not updated` line leaves the branch as it was; go on.
3. **Worktrees.** From each folder in the last check line's `paths` (the main checkouts), run `bash ../../skills/clean-worktrees/scripts/prune-worktrees.sh` and post its lines as they are.

## Resume

`/<set-skill> resume`, in any thread of the repo's project.

1. Rename this thread to `🧭 resume` and hold `<lead>` and the `environmentId`, as § Start step 2.
2. `orchestrate.sh resume <owner/repo> --thread <lead> --env <environmentId> --harness <harness>`, with the harness of this chat, as § Start step 3: the run's next threads start there. It prints the run's `run`, `name`, and `every`, and puts the newest board page in the run folder. Rename this thread to `🧭 <name>`. A stop that lists several unfinished runs: post it as is, ask the user which, then run this step again with `--run <run-id>` at the end.
3. Every run: the watcher as § Start step 4, then serve, post, and open the board, § Check, and § Snooze, as § Start step 5.
