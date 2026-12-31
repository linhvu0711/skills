# run-in-t3

Starts work in new T3 Code threads, from issues or from plain text. A problem or an idea in your own words gets `/triage`, `/ship`, or `/grill`, and you file no issue first. An issue gets the skill it needs: `/triage` for a bug, `/grill` for a seed, `/ready-pr` for an issue with an open PR, `/complete-task` for a task, and `/ship` for a sized ticket.

## Use it when

You work in T3 Code and want work to run in its own thread while you keep going in this one. Say what is wrong or what you want, or name the issues the way you would to a person:

- `/run-in-t3 the export button does nothing when I click it`: a problem in plain text. It picks the skill and starts.
- `/run-in-t3 triage that bug, and ship 3388`: the bug this chat found and issue 3388, a thread each.
- `/run-in-t3 42`: one issue.
- `/run-in-t3 12 and 14 together`: two tickets in one `/ship` thread, one PR.
- `/run-in-t3 12 14 15`: a thread for each, when all three go to `/ship`.
- `/run-in-t3 all of P1 in this epic`: the open tickets of that phase.
- `/run-in-t3 the whole epic`: every open ticket in it, in one `/ship` thread.
- `/run-in-t3 42 on PR 80` or `42 on feat/teams`: one ticket, its PR opened on that PR's branch or on that branch.
- `/run-in-t3 on this`, right after making an issue: it finds the issue in the chat.

Name a model, an effort, or how far `/ship` goes ("review the plan first", "ship it" to stop at a ready PR, or "ship and merge") in your words to change the defaults. Name none, and each `/ship` run picks its own ship mode from its plan.

## What you get

Plain text starts at once, and `/run-in-t3` never files an issue for it. Something broken or slow gets `/triage`, work that is decided gets `/ship`, and an idea or work with several parts gets `/grill`. Name the skill yourself, as in `triage this: …`, and it starts that one. The new thread cannot see this chat, so its first message holds the whole problem and the facts this chat found, each marked proven or suspected. For `/ship`, the agent first reads the code to size and rate the work. The thread then gets the model and effort an issue of that kind gets in the table below, and a model or effort you name wins.

The agent asks one question, and starts nothing for that text, when it cannot choose between two skills or the text is too vague, as in `something is off`. It also asks when it cannot tell which repo you mean. Text never starts `/ready-pr` or `/complete-task`, which need a PR or an issue, and work only you can do gets no thread.

The shared Router reads each issue's labels and open PRs and picks the skill, the model, and the effort. You can name `/triage`, `/grill`, or `/ready-pr` for an issue, as "triage 44", "grill it", or "ready the PR", and it beats the labels. A pick does not apply to a closed issue or to an epic itself, and `/ready-pr` needs one open PR:

| Issue | Skill | Tier |
|---|---|---|
| `bug` | `/triage` | 3 |
| `seed` | `/grill` | 4 |
| one open PR closes it | `/ready-pr` on that PR | 3 |
| `manual` | `/complete-task`, which posts what the task is and starts at once | 3 |
| `difficulty/easy`, `/medium`, or none | `/ship` | 3 |
| `difficulty/hard` | `/ship` | 4 |

A tier gives a model and an effort for each harness, in [model-tiers.md](../../core/subagents/model-tiers.md). The thread runs in the harness of the chat that starts it. `/ship` work of size XS to M is the exception: the small-ship switch in that file names the harness and model it runs on, at effort high for a hard ticket and medium for the rest, or `off` for the rule above.

A model or effort you name wins over the tier. When the switch's model cannot run, the thread starts in your harness at the ticket's tier. The same goes for a switch on Antigravity when Codex is out of quota or off in T3. Codex counts because the helpers that check work try it first and Antigravity next: with Codex gone, they need the quota the switch would use. Each issue gets its own thread unless your words group `/ship` tickets, as "12 and 14 together". A grouped thread takes the sizes of its tickets added up and the hardest Difficulty among them. A ticket with no difficulty label is rated by a helper before its thread starts: the label goes in the Label store on this computer, and the two answers in a comment on the issue. Issues that need different skills each get their own thread, and when your words leave the grouping unclear, it asks before it starts anything.

An issue with no label that picks a skill gets a proposal: the skill it guesses, the model and effort, the reason, and a short quote from the issue. That issue does not start until you say yes, and plain text in the same request does not wait for it. Your yes goes in the Label store on this computer as a label (`bug`, `seed`, `manual`, or a size), not on the issue, so no skill has to guess that issue again.

A closed issue, a task that waits outside, and an issue with two open PRs get no thread, and the report says why.

The chat gets one line per thread, one line per issue or text with no thread, and a last line that says whether the chat closes. The reason says when the skill is the agent's guess:

```
#42 Login fails → #42 Login fails · /triage · claude-opus-5-6 medium (default) · bug
#12 #14 Add CSV → #12 #14 Add CSV · /ship · gemini-4-neon medium (default) · size M of 2 tickets
Export button does nothing → Export button does nothing · /triage · claude-opus-5-6 medium (default) · my guess: broken today
#16 Old idea · no thread, skipped
Archiving this chat.
```

When nothing is left in the chat, the agent closes it in T3 so you do not have to. It archives a chat that held only the command (`Archiving this chat.`), and settles one that held a talk, decisions, or other work (`Settling this chat.`). Work that moved to the new threads does not count as left. The chat stays open when no thread started or one failed to start, when a question, an issue, or a text in the report needs you, when the chat has unfinished work such as its own PR, or when you said to keep it open. It also stays open when the agent cannot tell, or when T3 refuses to close it. The last line then gives the reason, as in `Kept open: PR #80 is not merged`. The threads it started run on either way.

The thread gets the command with issue numbers, not URLs: `/ship --here #12 #14`, `/triage --here #42`, or `/ready-pr --here #80`. `--here` keeps the thread on the model it was started on. If `gh` in that checkout sees another repo, as a fork clone can, it gets the full URLs.

The script makes the repo a T3 project if it is not one yet. The agent starts each thread with T3's own tool, because `t3 thread start` cannot set the effort. A short name you give, as `sonnet`, is the newest T3 model of that name. Each thread runs in the permission mode of the chat that starts it. A `/ready-pr` thread starts in the worktree that holds the PR's branch when there is one. Your tree stays as it is: any branch, edits or not.

## Needs

- A T3 Code chat. The script runs the `t3` command that T3 names in `T3CODE_CLI_PATH`, or, when T3 leaves that unset, the running T3's own `t3`, found by the shared T3 lookup, [t3-cli.sh](../../core/subagents/t3-cli.sh).
- `gh` (signed in), `git`, and `jq`.
- `codex` (signed in) and `python3`, to see whether Codex has quota left. Without them, small `/ship` work goes where the switch says.
- A main checkout the shared checkout resolver can find: the map `~/.config/kickoff/repos.tsv` (`owner/repo<TAB>path`, set `KICKOFF_REPO_MAP` to move it), the current folder, or a search under `~/development` (set `KICKOFF_DEV_ROOT` to change it).
- The skills its threads start, installed for the harness each thread runs in: [ship](../ship/), [triage](../triage/), [grill](../grill/), [ready-pr](../ready-pr/), and [complete-task](../complete-task/).

## Fits with

- Asks the shared Router, `../../core/route/router.sh`, about each issue, as [ship-set](../ship-set/) does, so both skills start the same step for the same issue.
- Builds each thread's folder and first message with the shared launcher, `../../core/launch/line.sh`, starts it by the shared launch steps, `../../core/launch/launch-t3.md`, and closes the old chat by the shared rule, `../../core/launch/settle-t3.md`.
- Guesses a step for an unlabeled issue, and for plain text, by the shared rules in `../../core/route/propose.md`, and writes your yes to the Label store with the shared label writer, `../../core/route/answer-label.sh`.
- Often follows [file-issue](../file-issue/) or [capture](../capture/), which make the issue. Plain text needs neither.
