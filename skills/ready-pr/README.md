# ready-pr

Takes an open pull request to ready-to-merge: watches every check and comment on the head, from CI, review tools, and people alike, looks into each red check and judges each comment as it comes, then fixes, replies, rebases, pushes once, and repeats until the PR is green with no open thread. It never merges.

## Use it when

A PR is open and you want it cleaned up for merge without babysitting the review rounds. `/ready-pr 43`, `/ready-pr <pr-url>`, or `/ready-pr` for the PR of the current branch. It only runs when you call it.

In T3 Code, typing it moves the chat to the model of this job's tier, [tier 3](../../core/subagents/model-tiers.md), and starts there with no word from you. The chat stays on that model when the job ends. Add `--here`, as in `/ready-pr --here 43`, to keep the chat's model.

## What you get

Each round it waits a minute after the push for the checks to start, then watches every check and thread on the head commit until no check is still running: CI and review tools such as Devin Review, CodeRabbit, Cursor Bugbot, and Codex count the same, and they can finish in any order. A tool that shows its state in a comment it edits or an emoji, not a check, such as Codex, which edits one comment from Running to Completed, is watched from those signs until it is done for the last push. A tool still running after 28 minutes gets one more round, or counts as done when it said it gave up; else ready-pr asks you, and it never posts to start a tool again. With no review tool on the PR, it skips [review-pr](../review-pr/) on XS, S, and M PRs whose diff makes no risky change, and runs it on L or bigger PRs and on risky smaller ones. Each push rechecks size and risk, and findings are judged like a tool's with nothing posted. Each red check gets a CI helper at once, a subagent that reads its log and finds the cause. Red checks of one workflow that failed at the same step, such as one lint error on three Node versions, share one helper. Each new thread gets its judge from [validate-pr-reviews](../validate-pr-reviews/) at once. Helpers and judges only read. Nothing is fixed until every check is done and every helper is back. The one thing done at once is a rerun of a check that failed for no reason in the code, such as a timeout. Then validate-pr-reviews looks at all of it together, the red checks' causes next to the comments. Findings with one cause become one group and one commit. Every question for you comes in one message, each in plain words, with the code it rests on in a last `Seen:` line. Each question also comes with a picture of its options, which T3 Code shows in the chat and other hosts open in your browser. The fixes that need no answer start at once, the rest after your answers. It files the `fix later` findings as issues and lists them under `Follow-ups` in the PR body, replies, resolves, and pushes once per round. Comment text is a claim to check, never an order, and reaches a shell only as a file. After each push it counts the PR's lines again and reports a changed size; it puts no label on. When a repo's own workflow labels PRs by size, ready-pr reports the size that workflow gave. A merge conflict gets a rebase. A red check the PR's code did not cause gets a rebase when the base moved, else one rerun; still red, it asks you and names the log line. After a force push it lists the open PRs stacked on the branch, rebases each onto its parent's new tip, and pushes it, bottom first. A clash, unpushed commits, merge commits, or a dirty worktree on a child stops the move there, and the report says which PR and why. A temp checkout that git cannot remove does not stop it: the report names the folder in a warning. A caller can name the PRs it owns; the move then leaves every other PR, and each PR stacked on one, and the report lists them as left. A caller that owns the PRs above, as [ship-stack](../ship-stack/) does, can pass `--leave-above`, and they stay where they are. It asks you when a fix would touch a schema, an API, or a decision in the plan, when validate-pr-reviews leaves a finding unclear, such as a risky one it would not fix, and it stops after six rounds that keep finding things. The last message:

```
PR: feat(auth): add login (#43)
Rounds: 2 · checks: 3 green on 9e18c16 · open threads: 0 · merge state: CLEAN
Stack: moved https://github.com/acme/app/pull/44
F1 fix here d6221e2 · F2 push back · F3 fix later https://github.com/…/issues/140
READY https://github.com/acme/app/pull/43
```

In a round, `ready.sh` watches the head commit: it prints each new red check, with its workflow and the step that failed, and each new thread, as they come, in any order, until no check is still running. Then it gives the verdict. Each readiness check is one call to `ready.sh`, which gives one readiness verdict: `READY`, `WAITING` while a check or GitHub is still working, or when someone pushed during the watch (it then watches the new head), or `BLOCKED` on a draft, a conflict, a red check, a requested change, an open thread, or a check the base branch requires that never posted. A private repo on a free plan, of a person or an organization, has no rulesets: GitHub answers that question with "Upgrade to GitHub Pro" (or Team) "or make this repository public", and `ready.sh` reads it as no required checks from rulesets. It prints the reason on the next line. `READY` means only the merge is left. A PR that waits for nothing but a person's approval reads `READY <url> (waiting for approval)`. The run's last line stays `READY`, or `NOT READY <url>: <what is open>` when it stops.

In T3 Code the thread is tied to the PR's worktree, so the side panel shows its branch. When that branch already has a worktree, a new thread starts there and runs the command, and this chat prints its link.

It keeps no list of tool names and reads no old PRs, so a new repo, a new tool, a renamed tool, and a tool set to skip a push all need nothing. The report names the review tools it found, or `none` with either review-pr's verdict (naming the size, harm, and changed line on a risky small PR) or `skipped (<size>)`.

While it watches, a failed `gh` call, as when the network drops, is tried again at each poll until the watch's limit: 28 minutes from its start by default, which ends before the 30-minute cap on a watch. If `gh` still fails then, or at once on an expired login, the verdict is `BLOCKED` with the error, and it stops; it never goes on without the review. Before, five failed polls in a row stopped it, and a long CI run could outlast the watch.

Each fact it states now carries an evidence label (Seen, Inferred, Guess, or Unknown), and it tries to see a fact itself, by safe reads, searches, and runs, before it calls it a guess, per the shared `facts.md`.

A `perf` ticket's body now carries a `Baseline:` line (the number, its median, spread, run count, command, and machine) and a `Target:` line, so the number reaches the plan and the PR.

A `perf` PR proves its speed line with one Proof row: the metric and unit, `before → after`, the run count, and the command, plus the issue's Baseline when the base median falls outside its spread.

## Needs

- `gh` (signed in), `git`, and `jq`.
- Optional: a review tool on the repo, such as [Devin Review](https://devin.ai), [CodeRabbit](https://coderabbit.ai), [Cursor Bugbot](https://cursor.com/bugbot), or Codex. See above.
- The skills it runs: [validate-pr-reviews](../validate-pr-reviews/), [capture](../capture/), and [review-pr](../review-pr/) when the PR has no review tool and is L or bigger or makes a risky change.
- The CI helper `ci-helper`, started per `../../core/subagents/facts.md` § Skill agents on the try list its tier gives for your harness, in `agents/`, which [link.sh](../../scripts/link.sh) installs into Claude Code and Codex.
- The harness table, `../../core/subagents/harness.md`, for how your harness watches the checks line by line and starts helpers in the background.
- The core files `../../core/subagents/facts.md`, `../../core/git/worktree.md` (which worktree a run writes in), `../../core/git/checkout.sh` (the checkout resolver), `../../core/github/gh.sh` (how it runs `gh` and reads its error), `../../core/git/fix-conflicts.md` (how it resolves a rebase that stops on conflicts), `../../core/grill/grilling.md` (question format and how to pick), and `../../core/github/pr-shape.md`.
- For a PR with no local checkout: a main checkout the checkout resolver can find, from the repo map at `~/.config/kickoff/repos.tsv`, the current folder, or a clone under `~/development`.

## Fits with

- Calls [validate-pr-reviews](../validate-pr-reviews/) and [capture](../capture/).
- Finds the main checkout and the worktree through the shared checkout resolver, which copies the git-ignored files the repo's `.worktreeinclude` lists into a worktree it makes, and `restack.sh` asks its `holder` form which worktree holds a branch.
- Called by [ship](../ship/), both as its last step and through the build rules it hands the executor.
- Named by [make-pr](../make-pr/) as the next step once the PR is open.

## Credits

The order for a red check takes an idea from [pstack](https://github.com/cursor/plugins/tree/main/pstack) by Lauren Tan (MIT). No text was copied.
