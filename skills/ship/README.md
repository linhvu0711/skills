# ship

Takes an issue, a plan you already made, or work you agreed on in the chat, to a pull request, in one run: plan it, build it, make it ready, and merge it when that is the right call. How far it goes is the ship mode, and the agent picks it from its own plan unless you type one.

## Use it when

You have a ready issue and want the whole path done without starting each step by hand. It takes the same arguments as [make-plan](../make-plan/). Name an issue or PR any way: a URL, `42`, `#42`, or words that point at one in the chat.

- `/ship <issue>`: one ticket, one PR.
- `/ship <epic> #12 #14`: those tickets from the epic, one plan, one PR.
- `/ship <issue> #14 #15`: a set of plain tickets, one plan, one PR.
- `/ship <epic>`: every open ticket in the epic, one plan, one PR.
- `/ship <issue> on <pr>` or `on <branch>`: one ticket, its PR opened on that PR's branch or on that branch. Each form above takes `on` the same way; with no `on`, the PR opens on the repo's base branch.
- Any of the above with `devin` or `cursor` at the end: built in the cloud instead.
- `/ship` with no issue named, and words after it or none. What the chat holds picks the start:
  - a build this chat started: the words are an answer or a follow-up for it. [build-and-prove](../build-and-prove/) builds the follow-up and does again only what it touches, then [make-pr](../make-pr/) opens or updates the PR;
  - a plan that `/make-plan` made in this chat: it skips the planning and starts at the build, and words with it are an edit to the plan;
  - neither: it plans the work this chat agreed on, with no issue. It prints a short brief (title, size, Done-when lines) and goes on. If the chat left a gap, it stops and names [grill](../grill/). The PR has no `Closes #<n>` line. A plan with no issue builds only on your machine: the cloud needs an issue, so make one with [file-issue](../file-issue/) first.

Put `--review`, `--ready`, or `--merge` first to set the ship mode, as in `/ship --merge <issue>`. Add `--here` to build in this thread on its model. In T3, `/ship` first checks the model. It sizes and labels the issue, and the Router gives the model: [tier 4](../../core/subagents/model-tiers.md) for a hard ticket, tier 3 for the rest, in the harness you are in. When the chat has another model or effort, the chat moves to it, says so in one line, as `Model: sonnet medium → opus high`, and starts there with no word from you. It stays on that model when the run ends.

Work of size XS to M goes where the small-ship switch in the tier file says. When that is another harness, `/ship` starts a new thread there with the same `/ship` line and ends with the new thread's link. It then closes the old chat: it archives a chat that held only the command (`Archiving this chat.`), settles one with nothing left after a talk or other work (`Settling this chat.`), or keeps it open (`Kept open: <why>`) when something is left or T3 cannot close it. When it stays in the current thread, it closes nothing. When the switch's model cannot run, the work runs in your harness at the ticket's tier, and the line says why. The same goes for a switch on Antigravity when Codex is out of quota or off in T3.

It only runs when you call it.

## What you get

**The ship mode.** One of three, for the whole run:

- `review`: the plan opens as a page in your browser and nothing is built until you say `go`. To change the plan, name a ref and what to change, as in `S2: keep JSON as the default`; the page is rebuilt and the run waits again. `stop` ends the run with nothing built and keeps the plan file. After `go` it goes on as `ready` does.
- `ready`: no stop. The run ends at a PR that is ready to merge. The merge is yours.
- `merge`: no stop. The run merges each PR once it is ready, then removes the merged worktrees.

With one of the three options, that mode is used. With none, the agent reads the plan's Review block (Blast radius, Choices, Risks) and the issue, and picks by its own judgment. There are no fixed rules, since a list of rules misses each risk it does not name. When it is unsure between two, it takes the safer one. Typing `/ship` with no option is your go-ahead to merge when the agent picks `merge`.

Two guards stay in every mode. The plan's big forks still stop for you. A hard-to-undo choice the plan decided on its own, marked in its choices, weighs toward `review`, so you see it before anything is built. And before each merge the agent picked, it reads the PR's real diff again; if the change is riskier than the plan said, it does not merge the PR, and the report says so. It can only move to a safer mode, never a riskier one. A mode you typed is not stopped by that check: the worry goes in the report.

**The plan,** from [make-plan](../make-plan/), as a `.md` file, unless the chat already has one. Your checkout can be on any branch, with edits or not; make-plan reads a copy of the base branch and leaves your tree alone. Unless the ship mode is `review`, no page opens: the chat gets a short summary with the file's path, and the run goes on. When either of make-plan's plan checkers fails, the run takes `review` and waits for your `go`, since a check the plan was due did not run.

**The run.** It keeps a todo list of its steps and of each skill it runs, so it keeps its place when the chat is compacted; with no todo tool in the host, it keeps the list in the chat. A step it skips stays in the list with the reason. It never merges outside its merge step, never force-pushes a branch it did not make (it hands ready-pr's restack the PR it opened, and the restack leaves the rest), never closes a PR; the rules sit together at the top of the skill. A worktree left from an earlier ticket goes only through [clean-worktrees](../clean-worktrees/), which checks the merge first, and only when no other ticket is building in the repo, since a fresh worktree with no PR also counts as merged; never by hand. Then the route:

- **Local**, the default, for every plan, with UI walks or without: [build-and-prove](../build-and-prove/) builds it in a git worktree under `~/development/worktrees`, or in T3 Code in the thread's own worktree, so the side panel shows the branch and its changes. A second `/ship` in the same thread uses that worktree again, on a new branch. It writes and tests each slice on the local machine, and, for a plan with walks, runs the app and the Gates the PR's CI does not run in one proofbox Sandbox and has a walker film the walks. A plan with no UI starts the Sandbox only for the Gates the PR's CI does not run, and leaves the rest to CI. Then [make-pr](../make-pr/) opens the PR with the screenshots and videos, and [ready-pr](../ready-pr/) takes it through review. ready-pr finds the review tools on the PR from what the PR shows, with no list of names. With none there, ready-pr skips [review-pr](../review-pr/) on safe PRs of M or smaller, and runs it on L or bigger PRs and on risky smaller ones, judging and fixing its findings like a tool's, with nothing posted. Each push of fixes gets a new review; after three rounds that push, one last review fixes nothing and stops the run if it still finds something. Review fixes run their tests on your machine. Before each push of fixes, build-and-prove's follow-up does again only what the fixes touch: the Gates the PR's CI does not run, the videos whose walks the fixes reach (a fix on a path no walk takes keeps its video), and the perf measure when the fixes touch the code the perf command runs. After the push, make-pr updates the PR from the proof folder. A caller that names a place command (`--place`) is asked for the PR's base after the build: `BASE <branch>` opens the PR there, and `MOVE <branch>` moves the branch onto it, tests again, and asks again. A failing place command stops the run before the PR.
- **Cloud**, only when the command names `devin` or `cursor`: that agent builds it through [build-in-cloud](../build-in-cloud/). A Windows plan asks first, since proofbox has no Windows.

It stops only for a ticket someone else is already on, the plan's big decisions, the build's surprises, and a review finding it cannot settle alone, such as a risky one it would not fix.

**The merge,** in ship mode `merge`:

- A PR is merged only when its ready step says `READY` with no wait for a person's approval. A PR that is not ready, or waits for an approval, stays open.
- It merges only at the head commit that the ready step checked. If someone pushed after that check, GitHub refuses the merge and the run stops.
- The method is a merge commit when the repo allows it, else squash, else rebase. A merge commit keeps one commit per slice.
- It never uses `--admin`, auto-merge, or a merge queue, and never pushes to the base branch. The repo's branch rules stay in force.
- After the merge, [clean-worktrees](../clean-worktrees/) removes the worktrees whose PR merged, with their branches. In T3 Code the thread's own worktree stays, since the thread is in it, and the report says so; the next `/clean-worktrees` from another chat removes it.
- A PR on another PR's branch (`on <pr>`) is made ready but not merged, since that PR is not this run's. A PR on a branch you name (`on <branch>`) merges into it.

**The last message.** One `Ship mode:` line per PR, above its last line. The PR body has no ship mode:

```
Shipped: #42 login · feat/42-login · S: 4 files, 1 package, 96 lines
Route: local · built by: session · walks: 3 in round 2 · review rounds: 2 · Filed: none
Worktree: ~/development/worktrees/acme/app/feat-42-login
After merge: /clean-worktrees
Ship mode: ready · small fix, no schema or API, no risk in the plan
READY https://github.com/acme/app/pull/43
```

- A PR that waits only for a person's approval ends with `READY <url> (waiting for approval)`.
- Ship mode `merge` ends with the merge line, `MERGED https://github.com/acme/app/pull/43 merge 4f2a1b0`, and the lines `clean-worktrees` printed in place of the `After merge` line. A PR it did not merge ends `NOT MERGED <url>: <why>`.
- A mode you typed reads `Ship mode: merge (set) · <worry or none>`.
- A PR the re-check held back reads `Ship mode: ready (was merge) · <why>`, and ends with its `READY` line.

Each fact it states carries an evidence label (Seen, Inferred, Guess, or Unknown), and it tries to see a fact itself, by safe reads, searches, and runs, before it calls it a guess, per the shared `facts.md`.

## Needs

- `gh` (signed in, and allowed to merge in the repo for ship mode `merge`), `git`, `jq`, and `python3`.
- The skills it chains: [make-plan](../make-plan/), [build-and-prove](../build-and-prove/), [make-pr](../make-pr/), [ready-pr](../ready-pr/), and [build-in-cloud](../build-in-cloud/) for the cloud, and what they need. build-and-prove needs proofbox.
- [clean-worktrees](../clean-worktrees/) for ship mode `merge`, and the shared conflict rules `../../core/git/fix-conflicts.md` for a rebase there that stops on conflicts.
- The core files `../../core/subagents/facts.md`, `../../core/plan/plan-page.md`, `../../core/github/gh.sh`, `../../core/launch/launch-t3.md`, `../../core/launch/settle-t3.md`, and how `merge.sh` runs `gh`.
- The harness table, `../../core/subagents/harness.md`, for the todo list and the watches it runs.
- For `review`: a browser on this machine for the plan page. With none, make-plan publishes the page as an artifact.
- For the cloud route: a Devin or Cursor account, as [build-in-cloud](../build-in-cloud/) describes.

## Fits with

- Calls [make-plan](../make-plan/), then [build-and-prove](../build-and-prove/) and [make-pr](../make-pr/), or [build-in-cloud](../build-in-cloud/) when you name the cloud, then [ready-pr](../ready-pr/), which runs [review-pr](../review-pr/) when no review tool reviewed the last push and the PR is L or bigger or makes a risky change.
- A failed readiness gate sends you to [grill](../grill/) first.
- Runs [clean-worktrees](../clean-worktrees/) at the end of a merge.
- [run-in-t3](../run-in-t3/) starts it in a new thread, and [ship-set](../ship-set/) starts it for each ticket it runs; else you run it.
- [ship-stack](../ship-stack/) starts it for each ticket with a place command: the thread asks the run for its place in the stack, and leaves the PRs above it to the run.

## Credits

The todo list and the order for a red check in [ready-pr](../ready-pr/) take an idea from [pstack](https://github.com/cursor/plugins/tree/main/pstack) by Lauren Tan (MIT). The split between a run that stops at a ready PR and a run that merges takes the idea of `full-stop` and `full-send` from [tstack](https://github.com/t3dotgg/tstack) by Theo Browne (MIT). No text was copied.
