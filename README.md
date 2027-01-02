# skills

Agent skills for Claude Code, Codex, and Antigravity, from planning an issue to a pull request that is ready to merge. The repo is for reading and borrowing: open a skill, read how it works, and take what helps you. There is no install support yet: `npx skills add` takes only folders with a `SKILL.md`, so it leaves out the core the skills share. Each skill's README says what it needs.

## The flow

Work starts in two places: you settle what to do, or a health skill finds it. Both end as issues, and you build them.

### 1. Settle the work

```mermaid
flowchart LR
  capture e1@-->|seed| grill
  capture e2@-->|bug| triage
  triage -.->|open choice| grill
  triage -->|cause found| toissue[file-issue]
  grill -->|one or more separate tickets| toissue
  grill -->|linked tickets, or many from a seed| toepic[file-epic]
  grill e3@-->|UI change| proto[create-prototype]
  toissue e4@-->|XXL| toepic
  toissue --> next(["issue or epic · go to 2"])
  toepic --> next
  classDef youRun stroke-dasharray: 9\,5
  class e1,e2,e3,e4 youRun
```

Solid line: starts the next skill by itself. Long dashes: you run the next skill. Dots: calls a skill, then goes on. A round box says where the work goes next.

Not drawn: when work is not ready, file-issue and file-epic stop and name grill or triage for you to run. file-issue first parks a loose idea or bug with capture.

- Start with [grill](skills/grill/) when you have a plan or a design to settle. It files the work by itself: each ticket with [file-issue](skills/file-issue/), or a phased epic with [file-epic](skills/file-epic/) when the tickets depend on each other.
- [capture](skills/capture/) parks an idea or a bug as an issue and stops. Later you grow a seed with grill (`/grill #88`), or give a bug to [triage](skills/triage/), which finds the cause and writes the fix ticket. Triage calls grill when the fix has an open choice. It also takes a bug you describe in words: it shows its report, and files the ticket when you say `file`.
- Before grill files a change to a screen, it asks you to run [create-prototype](skills/create-prototype/). [create-diagram](skills/create-diagram/) draws how the code is built, when a question needs a picture.
- [explain-why](skills/explain-why/) answers why code is the way it is, from its history.

### 2. Build and ship

```mermaid
flowchart LR
  issue(["issue"]) e1@--> starters
  issue e2@--> ship
  subgraph starters ["a thread per issue, by its labels"]
    direction TB
    t3[run-in-t3]
    orch[ship-set]
    stack[ship-stack]
  end
  starters -->|ready to build| ship
  starters -->|manual| task[complete-task]
  starters -->|open PR| rp
  starters -->|seed or bug| back(["seed or bug · go to 1"])
  subgraph ship ["ship: runs all four by itself. Alone, you run each step."]
    direction LR
    mp[make-plan] --> bp[build-and-prove] --> pr[make-pr] --> rp[ready-pr]
  end
  ship -.->|devin or cursor: builds and opens the PR| cloud[build-in-cloud]
  mp e3@-->|issue plan| cloud
  rp -.->|each comment| vpr[validate-pr-reviews]
  ship -->|review or ready| ready(["PR ready: you merge"])
  cloud --> ready
  ship -->|merge| merged(["PR merged"])
  task --> closed(["task done"])
  classDef youRun stroke-dasharray: 9\,5
  class e1,e2,e3 youRun
```

Solid line: starts the next skill by itself. Long dashes: you run the next skill. Dots: calls a skill, then goes on. A round box says where the work goes next.

Not drawn: run-in-t3 also starts from plain text, with no issue. ship-stack leaves out an issue that already has an open PR. When an issue is not ready, make-plan stops and names grill or triage for you to run.

- [ship](skills/ship/) runs the four steps in one run: plan, build and prove, open the PR, and ready it. After the plan it picks a ship mode: `review` opens the plan as a page and builds only after you say `go`, `ready` stops at a PR that is ready to merge, and `merge` merges it. Type `--review`, `--ready`, or `--merge` to pick the mode yourself. It builds on your machine by default; add `devin` or `cursor` to build in the cloud with [build-in-cloud](skills/build-in-cloud/).
- [run-in-t3](skills/run-in-t3/) starts the next skill for each issue in a new T3 Code thread. It also takes a problem or an idea in plain text, with no issue: it picks triage, ship, or grill and starts at once. For issues, [ship-set](skills/ship-set/) does the same for a whole set of issues from one pinned thread, every few minutes, until all are closed. Both pick the skill from the issue's labels: ship, [complete-task](skills/complete-task/) for a manual task, [ready-pr](skills/ready-pr/) for an open PR, or grill and triage for a seed or a bug.
- [ship-stack](skills/ship-stack/) runs a set of issues in one repo into one stack of PRs, each PR on the last one done. It merges nothing: it stops when the whole stack is ready for you to merge.
- To go step by step, run [make-plan](skills/make-plan/) yourself. Then build the plan on your machine with [build-and-prove](skills/build-and-prove/), which runs the Gates your CI does not run, and films the plan's walks, in one proofbox Sandbox, or send it to Devin or Cursor with build-in-cloud, which watches the session until the PR is ready.
- After build-and-prove, [make-pr](skills/make-pr/) opens the PR with its proof folder, and ready-pr takes it through review. ready-pr checks each review comment with [validate-pr-reviews](skills/validate-pr-reviews/) and resolves a stuck rebase by the shared conflict rules.
- Built it yourself? Run make-pr, then ready-pr.
- [review-pr](skills/review-pr/) is a separate review you run by hand on any PR. [clean-worktrees](skills/clean-worktrees/) removes the worktrees of merged PRs; ship and ship-set run it after a merge.

### 3. Keep the codebase healthy

```mermaid
flowchart LR
  subgraph audits ["same flow after the report"]
    direction TB
    a1[audit-architecture]
    a2[audit-ci]
    a3[audit-coding-standards]
    a4[audit-tech-debt]
    a5[audit-agent-sessions]
    a6[audit-agent-files]
    a7[audit-agent-speed]
    a8[audit-speed-and-cost]
    a9[cut-agent-cost]
  end
  audits -.->|open choice| grill
  audits -.->|2 or more tickets| toepic[file-epic]
  audits -.->|1 ticket| toissue[file-issue]
  audits e1@-->|dropped bug, cause unknown| back(["triage · go to 1"])
  toepic --> next(["issues · go to 2"])
  toissue --> next
  classDef youRun stroke-dasharray: 9\,5
  class e1 youRun
```

Solid line: starts the next skill by itself. Long dashes: you run the next skill. Dots: calls a skill, then goes on. A round box says where the work goes next.

- Each of these skills looks at one thing and shows its findings on a report page: [audit-architecture](skills/audit-architecture/) the design, [audit-ci](skills/audit-ci/) the CI runs, [audit-coding-standards](skills/audit-coding-standards/) the coding rules, [audit-tech-debt](skills/audit-tech-debt/) the code that teaches agents bad habits, [audit-agent-sessions](skills/audit-agent-sessions/) the past agent sessions, [audit-agent-files](skills/audit-agent-files/) the agent files, [audit-agent-speed](skills/audit-agent-speed/) what your agents waited on, [audit-speed-and-cost](skills/audit-speed-and-cost/) what makes your app's users wait or costs you money, and [cut-agent-cost](skills/cut-agent-cost/) what your agents cost.
- After the report they all run the same steps: grill on each open choice, a gap check by a second model when two or more finds are left, a change list, your `go`, then the tickets. Two or more tickets in one repo go into an epic with file-epic; one goes to file-issue. A find you drop that is a bug with no known cause points you to triage.

## Skills

### Settle the work

| Skill | What it does |
|---|---|
| [capture](skills/capture/) | Files a raw idea or a bug you just saw as a small GitHub issue, so it is not lost. |
| [grill](skills/grill/) | Interviews you on a plan or a design, one question at a time, and writes the glossary and ADRs as answers settle. |
| [triage](skills/triage/) | Finds the root cause of a bug, or the hot spot behind something slow, then files the fix ticket: at once from an issue, or when you say `file`. |
| [explain-why](skills/explain-why/) | Answers why code is the way it is from git history, the PR and its reviews, the issue, the ADRs, and past sessions, each reason with an evidence label and its source. |
| [create-prototype](skills/create-prototype/) | Builds a clickable HTML prototype of a UI change inside your app's real shell, before anyone writes the real code. |
| [create-diagram](skills/create-diagram/) | Draws a diagram of your code as an interactive HTML page, built only from facts found in the code. |
| [file-issue](skills/file-issue/) | Turns what the chat settled into one typed, sized GitHub issue an agent can pick up cold. |
| [file-epic](skills/file-epic/) | Cuts a large piece of work into a phased GitHub epic with native sub-issues and blocked-by edges. |

### Build and ship

| Skill | What it does |
|---|---|
| [run-in-t3](skills/run-in-t3/) | Starts issues or plain text in new T3 Code threads, each with the skill it needs: /ship, /triage, or /grill, and for an issue also /ready-pr or /complete-task. |
| [ship-set](skills/ship-set/) | Runs a set of issues to closed from one pinned T3 Code thread, starting one thread per issue at each new stage. |
| [ship-stack](skills/ship-stack/) | Runs a set of issues into one stack of PRs from one T3 Code thread, each PR on the last one done, and stops with the whole stack ready to merge. |
| [ship](skills/ship/) | Takes an issue from plan to a pull request in one run. After the plan it picks how far to go: wait for your review of the plan, stop at a ready PR, or merge it. You can pick it yourself. |
| [make-plan](skills/make-plan/) | Turns a ready issue, several tickets, or an epic, into a plan a coding agent can follow cold: seams, tests, slices, doc updates, UI walks. |
| [build-and-prove](skills/build-and-prove/) | Builds a plan on your machine. For a plan with UI walks, it runs the app and the Gates CI does not run in one proofbox Sandbox and has a walker film the walks as proof; a plan with no UI starts the Sandbox only when CI leaves it a Gate to run. |
| [build-in-cloud](skills/build-in-cloud/) | Sends the plan to a Devin session or a Cursor cloud agent and watches it until the PR is ready. |
| [complete-task](skills/complete-task/) | Does a task issue's steps in your browser, and stops only for the steps that are yours. |
| [make-pr](skills/make-pr/) | Opens a pull request in the same shape as every PR these skills make, with build-and-prove's screenshots and videos when given its proof folder. |
| [review-pr](skills/review-pr/) | Reviews a pull request on three separate checks (logic, scope, standards), with your repo's own rules folded in. |
| [validate-pr-reviews](skills/validate-pr-reviews/) | Checks every finding in a review before you act on it: is it true, did this PR cause it, is it worth fixing. |
| [ready-pr](skills/ready-pr/) | Takes an open pull request to ready-to-merge: judges every review comment, fixes, replies, and repeats. |
| [clean-worktrees](skills/clean-worktrees/) | Removes the worktrees whose PRs are merged, with their branches, and lists every other worktree with the reason it stays. |

### Keep the codebase healthy

| Skill | What it does |
|---|---|
| [audit-architecture](skills/audit-architecture/) | Finds design problems across the repo, shows each as a card with a before and after diagram, then files the redesigns. |
| [audit-ci](skills/audit-ci/) | Times a repo's GitHub Actions runs, finds what makes CI slow, dishonest, or unsafe, shows a report, then grills you and files the fixes. |
| [audit-coding-standards](skills/audit-coding-standards/) | Makes your repo's `CODING_STANDARDS.md` when it has none, and checks it when it has one: researches your stack, reads your code, shows a report page, asks only your choices, then files tickets, with the rules in a docs ticket. |
| [audit-tech-debt](skills/audit-tech-debt/) | Finds what teaches agents bad habits: bad comments, unused code, copies, and hacks. Shows them on a report page, and after your go files tickets, with comment edits and rules in a docs ticket, and changes no file in the repo. |
| [audit-agent-sessions](skills/audit-agent-sessions/) | Reads sessions from every harness it has an adapter for, and PRs no session touched; finds where the agent struggled and what worked, and turns what repeats into shared fixes: checks, pointers, standards, skills. |
| [audit-agent-files](skills/audit-agent-files/) | Sweeps the agent files line by line: what repeats the code, what a program owns, what needs judgment, and which files no agent opened in 30 days. Files a ticket for each after your go, with no text edited. |
| [audit-agent-speed](skills/audit-agent-speed/) | Times what your agents waited on in past sessions, runs the worst commands again to measure their CPU and memory, and shows the biggest wins first. Files the fixes after your go. |
| [audit-speed-and-cost](skills/audit-speed-and-cost/) | Finds what makes your app's users wait or costs you money, measures each problem, and shows the biggest savings first. Files the fixes after your go. |
| [cut-agent-cost](skills/cut-agent-cost/) | Shows what your agents cost and why, across your machines, with the biggest savings first. Files the fixes after your go. |

### Any time

| Skill | What it does |
|---|---|
| [recall](skills/recall/) | Rebuilds where you left off on a topic from recent Claude Code, Codex, and Antigravity sessions, with the live state of each PR. |
| [clarify](skills/clarify/) | Explains what the agent said when you did not follow it, from the session first. |
| [unslop](skills/unslop/) | Edits prose so it stops sounding like an AI wrote it. |
| [write-for-agents](skills/write-for-agents/) | A reference for writing documents agents read: skills, `AGENTS.md`, `CLAUDE.md`. |
| [embed-source](skills/embed-source/) | Puts a library's full source next to your repo, at the version you install, so agents read real code. |
| [read-source](skills/read-source/) | Answers one question about how a library behaves from its code and tests, at the version your project uses, and leaves your repo unchanged. |
| [use-mac](skills/use-mac/) | Works in the desktop apps on your Mac in the background: opens, reads, clicks, and types across apps, and proves each step. |
| [teach](skills/teach/) | Teaches you a topic over many sessions in a folder of its own: asks why you want it, finds sources, and writes short lessons with practice. |
| [sync-harnesses](skills/sync-harnesses/) | Checks that every harness on this machine has the skills, subagents, hooks, and rules, remakes missing links, and reports the rest. |

## Install

Clone the repo, then turn on its hooks once:

```
git config core.hooksPath scripts/git-hooks
bash scripts/link.sh
```

`scripts/link.sh` links each skill into `~/.agents/skills`, `~/.claude/skills` (Claude Code), and `~/.gemini/config/skills` (Antigravity), and writes each skill agent, `skills/<name>/agents/<agent>.md`, and the explorer and the runner, `agents/<agent>.md`, as a Claude Code agent in `~/.claude/agents/` and a Codex agent in `~/.codex/agents/`, each on the last try of its try list, that harness's own model. It also wires each hook in [hooks/](hooks/), such as the [subagent gate](hooks/subagent-gate.md), into Claude Code (`~/.claude/settings.json`), Codex (`~/.codex/hooks.json`), and Antigravity (its `skills-hooks` plugin), as the hook lines at the top of each file say. Antigravity gets no agent files: you run it only inside T3, which starts each helper on its try list. Its hooks go in a `skills-hooks` plugin that link.sh writes in `~/.gemini/config/plugins/`. Codex asks you to trust each new or changed hook at its next start. It links Antigravity's plugins folder, `~/.gemini/config/plugins`, into each private Antigravity folder that T3 Code keeps under `~/.t3/userdata/providers/antigravity/`, so a chat T3 starts sees the same plugins. With no such folder it prints one `skip:` line and makes the other links. It also writes each harness's rules file, `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, and `~/.gemini/GEMINI.md`, from [rules/](rules/), and leaves one you wrote by hand as it is. After that, the hooks run it on each commit, checkout, pull, and rebase in the main checkout, so a new or renamed skill or skill agent is found with no step by hand.

## Helper models

Each helper a skill starts, a skill agent or the explorer or the runner, names a tier, 1 to 4, and whether it is a checker. [core/subagents/model-tiers.md](core/subagents/model-tiers.md) turns those two into a try list for each main harness: the models a helper tries, in order. In T3 a helper takes its tries in turn. The main agent's own tool starts a try on its own harness; T3 starts the rest. Under a Claude main agent, for example, the logic reviewer of [review-pr](skills/review-pr/), a tier-3 checker, runs on GPT 6.3 Astra in Codex, then on Gemini 4 Neon in Antigravity, then on Claude Opus. Outside T3, a Claude Code or Codex helper runs on its last try, its own harness's model. So does one whose earlier tries all fail: a company is off in T3, T3 refuses the model, the try fails within a minute of its start, as it does when the company's quota is out, or the try is in Antigravity and the main agent does not run in full access (there, a helper asks you before each command). Each time a helper does not run on its first try, the skill's report gets one line that names where it ran and why each earlier try failed. A model swap or a new try order is one cell of that file. The five main jobs, `/grill`, `/triage`, `/ship`, `/ready-pr`, and `/complete-task`, name a tier too, as do the eight audit skills and cut-agent-cost, and take their model from the same table. [core/subagents/harness.md](core/subagents/harness.md) names the tool each harness uses for each step.

## Needs

- `gh`, signed in, for every skill that reads or writes GitHub issues and pull requests.
- `jq`, for the skills whose scripts read JSON: [ship](skills/ship/), [ship-set](skills/ship-set/), [ship-stack](skills/ship-stack/), [run-in-t3](skills/run-in-t3/), [build-and-prove](skills/build-and-prove/) when it starts a Sandbox, [build-in-cloud](skills/build-in-cloud/), [ready-pr](skills/ready-pr/), [embed-source](skills/embed-source/), and [sync-harnesses](skills/sync-harnesses/). In T3 Code, [grill](skills/grill/), [triage](skills/triage/), [complete-task](skills/complete-task/), the eight audit skills, and [cut-agent-cost](skills/cut-agent-cost/) need it too, to pick their model. So do `scripts/link.sh` and the [hooks](hooks/).
- `python3`, for the skills that ship a script or build an HTML page.

Optional, only for the skills that name them:

- T3 Code and its `t3` command: [run-in-t3](skills/run-in-t3/), [ship-set](skills/ship-set/), [ship-stack](skills/ship-stack/), and [cut-agent-cost](skills/cut-agent-cost/), which reads T3's own cost count and your linked machines when it is there.
- proofbox: [build-and-prove](skills/build-and-prove/), and [ship](skills/ship/) on its local route, for a plan with UI walks, or with a Gate your CI does not run.
- Devin: [build-in-cloud](skills/build-in-cloud/), and [ship](skills/ship/) when you name it, and Devin Review, or another review tool, for [ready-pr](skills/ready-pr/).
- Cursor: [build-in-cloud](skills/build-in-cloud/).
- macOS and `agent-desktop`: [use-mac](skills/use-mac/) and [complete-task](skills/complete-task/).
- Xcode's iOS simulator and AXe: [use-mac](skills/use-mac/), to check a web page on an iPhone.
- `opensrc`, from [this fork](https://github.com/linhvu0711/opensrc): [read-source](skills/read-source/), to fetch a library's source.
- The `impeccable` skill: [create-prototype](skills/create-prototype/) and [create-diagram](skills/create-diagram/), to match your design system.
- A tool with screens and flows from real apps, such as the Mobbin MCP: [create-prototype](skills/create-prototype/), for references.

## Credits

Some skills copy or adapt skills from other repos. Each of those skill folders holds its upstream's `LICENSE`, and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) lists every upstream with its license and commit. Skills that took only an idea thank their source in their own README.

## License

MIT, see [LICENSE](LICENSE). Copied and adapted files keep their upstream's license, as [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) lists.
