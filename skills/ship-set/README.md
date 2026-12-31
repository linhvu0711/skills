# ship-set

Runs a set of issues to closed from one T3 Code thread. Every few minutes it starts a new thread for each issue that is free and has reached a new stage.

## Use it when

You have more issues than you want to start by hand, and you work in T3 Code. Name the set the way you would to a person:

- `/ship-set 12 14 15`: these issues.
- `/ship-set epic 70`: every open sub-issue of the epic, and any it gets later.
- `/ship-set epic 70`, where a sub-issue lives in another repo: that issue shows as `repo#n` and starts in its own repo's T3 project.
- `/ship-set assigned to me`: your open issues, read once at the start.

The thread you type it in becomes the orchestrator. It takes the title `🧭 <the set>`, and stays the place where you steer the run. It runs when you call it, or when its watcher wakes it. Each command acts on the run whose thread you say it in. In a thread that leads no run, it stops with one line that lists the live runs.

## What you get

Each issue gets a thread, titled with its number and title as `#42 Export orders`, with the skill that fits where it is:

| Stage | How the orchestrator sees it | Thread |
|---|---|---|
| seed | a `seed` label | `/grill` |
| bug | a `bug` label | `/triage` |
| ticket | a size label, XS to XXL, or `ready-to-build` | `/ship`, which picks its own ship mode from its plan, or the ship mode you set |
| PR open | an open PR that closes it, opened before the run | `/ready-pr #<pr>`, or the PR's URL when it is in another repo |
| task | a `manual` label | `/complete-task --ready`: the thread says it is ready and waits for your `go`. One task at a time on this machine. |
| waiting | a `waiting` label on a task | none: say `resume #n` when the wait is over |
| epic | sub-issues | none: its open sub-issues join the set |
| unlabeled | none of the above | the one you answer to the orchestrator's proposal, or none |
| done | closed | none |

The orchestrator proposes a skill for each unlabeled issue, in one list in its thread: the proposal, the model and effort its thread would get, the reason, and a quote from the issue. For an issue it would ship, it also reads the code the issue touches and gives a size by the [size rules](../../core/sizing/size.md), with the facts behind it, such as `S: one path, about 4 files`. Its Difficulty helps pick the tier. A ticket with no difficulty label is rated by a helper before its thread starts: the label goes in the Label store on this computer, and the two answers in a comment on the issue. A helper that fails starts the thread as an unrated ticket, which counts as one that is not hard. Answer the whole list in one reply, such as `all yes, but #14 is grill`, or `skip #15`. An answered issue starts as soon as it is free. Your answer goes in the Label store on this computer as a label, not on the issue: `bug` for triage, `seed` for grill, the size label for ship, and `manual` for a task, which starts `/complete-task`. A `close` answer starts nothing and is yours. Change your answer, and the label the orchestrator wrote for the old one comes off; a label added another way stays. An issue whose labels already pick a step, as one sized meanwhile, gets no label. A label the store cannot write is named in the thread, and the thread starts anyway. Change a proposal to `#14 ship`, and the orchestrator sizes it from the code first. Answers live in the state file, so `/ship-set resume` keeps them. A ticket of any size ships, XXL too. An issue whose parts can ship on their own gets the proposal `Cut it with /file-epic` and starts nothing.

An issue starts only when every issue that blocks it is closed. The Router, `../../core/route/router.sh`, picks the stage, the skill, the model, and the effort, and you can name a model or effort that wins:

| Issue | Tier |
|---|---|
| `/grill` | 4 |
| `/ship`, `difficulty/hard` | 4 |
| `/ship`, `difficulty/easy`, `/medium`, or none | 3 |
| `/triage` | 3 |
| `/ready-pr` | 3 |
| `/complete-task` | 3 |

A tier gives a model and an effort for each harness, in [model-tiers.md](../../core/subagents/model-tiers.md), and a thread runs in the harness of the orchestrator's chat. `/ship` work of size XS to M is the exception: it goes where the small-ship switch in that file says, or by the rule above when the switch is `off`. When the switch's model cannot run, the thread starts in the orchestrator's harness at the ticket's tier. The same goes for a switch on Antigravity when Codex is out of quota or off in T3.

Each issue gets one thread per stage. When triage turns a bug into a fix ticket, the next check starts `/ship` on it. New sub-issues and the follow-ups `/ready-pr` lists in a PR body join the set by themselves.

A board page shows the run while it goes: four columns (Shape, Build, Review, Done), each one scrolling on its own, an orange YOU strip on each card that waits for you with what to do, a blue dot on each running thread, and buttons to its thread and PR. Its tab shows a small board icon and the run's name, so two runs of one repo have two tabs you can tell apart. The orchestrator thread posts its link at the start and on `/ship-set resume`. It reads only; you steer the run in the orchestrator thread.

The orchestrator never retries or answers a thread it started, and sends it one message only. When a PR gets conflicts, often after another PR of the run merged, and its thread has finished its turn, the watcher sends that thread `$ready-pr --here <pr-url>` by itself, with no turn in the orchestrator thread, once per PR head and one PR at a time. When that send fails, the watcher leaves it, and the card shows the error line after `/ready-pr send failed:`. An issue that gets a new thread in the same check leaves the conflict to that thread. A PR that closes two issues goes only to the thread of the first one in the set. `/ready-pr` rebases, resolves the conflicts, and takes the PR back to ready. A thread that runs, waits for you, failed, or was interrupted gets nothing. You handle every thread. A thread that fails, or ends with no new stage, waits for you to say `restart #n`. A thread that ends its turn with no new stage stays the agent's on the board for 10 minutes after its last update, since a /ship thread ends a turn each time it waits for its helpers. Only then do the board and the orchestrator thread ask you to restart it. One more: when a /grill or /triage thread has finished its turn and its issue moved to a new stage, the orchestrator reads its last turn and settles the thread, so it leaves your list. A thread that still needs you, with a question, an error, or work left, stays open, and so does one that failed; the orchestrator thread says why in one line. It settles a thread once: unsettle it and the run leaves it alone. It never settles a /ship or /ready-pr thread (ADR 0013, ADR 0015, ADR 0024).

A watcher on this machine checks every few minutes with no chat turn. It updates the board, sends `$ready-pr` on a conflict, and wakes the orchestrator thread only when the agent must act: a thread to start, a proposal to make, a thread to settle, a done run, three failed checks in a row, or a card that says YOU with no thread of its own to tell you, such as a launch that failed or a `/ready-pr` send that failed, once per card. Each check also fast-forwards your main checkout's default branch to GitHub's, in each repo the run works in. It uses the same rules as the end of the run, so it skips a branch with your own commits or with edits in the way. It never wakes the thread while that thread is busy. A woken check posts a line only for an issue that changed since the last check, and `check now` posts every issue. The thread snoozes itself, so it leaves your thread list, and unsnoozes when it needs you: a proposal you have not answered, a launch that failed, a check that failed, or while such a card waits. When the run is done, it posts the summary and stays at the top of your thread list, shown as finished. It does not move into Settled, and it comes back to the top after each later talk with you. When you talk to it during a run, it snoozes again once the talk is done, and stays in view while it waits on your answer. T3 still alerts on a turn in a snoozed thread until pingdotgg/t3code#27458 or a like fix ships. The watcher dies with the machine: after a restart, say `/ship-set resume`.

Say these in the orchestrator thread:

- `check now`, `check every 10 min` (1 minute at least; the start is 5).
- `pause`, `resume`, `stop`. Pause stops new starts and lets running threads go on. Pause and stop end the watcher. Stop keeps the run, so `/ship-set resume` in any thread picks it up again; with several stopped runs, it lists them and asks which.
- `add #16`, `remove #14`, `restart #12`.
- `ship merge #12` or `ship merge all`, and `ship review` and `ship ready` the same way, to set the ship mode: `review` waits for your `go` on the plan, `ready` stops at a ready PR, `merge` merges it. With none set, each `/ship` thread picks its own. A change reaches only issues whose ticket thread has not started.
- `#12 with sonnet xhigh`, or `all with opus high`. This wins over the table, and over the model a proposal named.
- `all yes`, `#14 grill`, `#14 yes`, `skip #15`: answer the proposals.
- `skip #16` on a task: take it out of the run, so the next task gets its turn.
- `resume #16` on a waiting task: take its `waiting` label off in the Label store, and start a new ready thread when the turn is free.

A check that cannot read GitHub or T3 starts nothing, and the watcher writes why to `watch.log`. After three in a row, the watcher wakes the thread, and it tells you why and what to do. When every issue is closed, with no open PR left on one, the watcher ends, and the orchestrator posts one summary line per issue (its stages, its PR, its threads), closes each epic of the run that is still open, since all its sub-issues are closed (an epic inside another epic of the run counts as done once its own sub-issues are, and closes first; it reads each epic again just before, so an epic whose sub-issue opened again stays open; an epic GitHub will not close stays open too, and its line says why), fast-forwards the default branch of the main checkout of each repo it started work in to GitHub's, so the cleanup sees the merged work (it skips a branch with your own commits or with edits in the way, and says why), and runs [clean-worktrees](../clean-worktrees/) in each of those repos. It closes no other issue, and no epic outside the run, such as the parent epic of a ticket you named.

The run lives in `~/.config/ship-runs/<owner>-<repo>/<start time>/state.json`, outside every checkout (set `ORCHESTRATE_HOME` to move it). It holds only what GitHub and T3 do not: the set, the ship modes, the model choices, each thread's id, the watcher and its interval, its proposals: each route, size, answer, and the label it wrote for that answer, and `task_turn`: the task issues this run holds the task turn for, which the other running runs read, so only one task thread runs on this machine at a time. Next to it sit `board.json`, the page's only data, `board.html`, the page, and `watch.log`, a line for each watcher check that failed, woke the thread, or sent `/ready-pr`, and a line for each repo a check fast-forwarded or could not fast-forward. Every save writes the run's status and failed checks into `board.json`, and only a good check writes its cards. A repo can hold several live runs. Each has its own watcher, state, and board. When two runs name one issue, the run that took it first works it, and the other shows it as waiting.

## Needs

- A T3 Code chat. The script runs the `t3` command that T3 names in `T3CODE_CLI_PATH`, or, when T3 leaves that unset, the running T3's own `t3`, found by the shared T3 lookup, [t3-cli.sh](../../core/subagents/t3-cli.sh), and the agent uses T3's tools for threads, the snooze, and the settle. The watcher is a background process on this machine. On macOS, the watcher and the board's page server run as launchd jobs. On Linux, they run in their own systemd scope when a user manager answers. Both keep running after the orchestrator thread goes idle or T3 Code restarts; elsewhere they run under nohup.
- `gh` (signed in), `git`, and `jq`.
- `python3`, for [serve.sh](../../core/page/serve.sh), which serves the board on 127.0.0.1.
- A main checkout the shared checkout resolver can find, as for [run-in-t3](../run-in-t3/).
- The [grill](../grill/), [triage](../triage/), [ship](../ship/), [ready-pr](../ready-pr/), [complete-task](../complete-task/), and [clean-worktrees](../clean-worktrees/) skills, installed for the harness of the orchestrator's chat.

## Fits with

- Starts each thread through the core: the Router, `../../core/route/router.sh`, picks the skill and effort, the launcher, `../../core/launch/line.sh`, gives the folder and first message, and the launch steps, `../../core/launch/launch-t3.md`, start the thread in the permission mode of this chat. Run it from a chat in full access, so the threads' helpers in Antigravity run without asking you at each command.
- Writes your yes to a proposal as the issue's label in the Label store through the shared label writer, `../../core/route/answer-label.sh`, which [run-in-t3](../run-in-t3/) uses too.
- Its threads run [grill](../grill/), [triage](../triage/), [ship](../ship/), [ready-pr](../ready-pr/), and [complete-task](../complete-task/). A `/ship` thread merges only in ship mode `merge`: one you set, or one its agent picked from the plan, per [ADR 0014](../../docs/adr/0014-the-agent-picks-the-ship-mode.md).
- [capture](../capture/) makes the seeds and bugs it starts from; [file-epic](../file-epic/) makes the epics.
