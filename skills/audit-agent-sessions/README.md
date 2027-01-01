# audit-agent-sessions

Looks back over your coding sessions, from every harness it can read, and over the PRs no session worked on. It finds where the agent struggled and what worked well, and turns what repeats into shared fixes to the repo's agent setup: a check, a pointer, a standard, a skill.

## Use it when

A session felt harder than it should have, the same kind of trouble keeps coming back, or you want to know what to change after a stretch of work. Type `/audit-agent-sessions` for the session you are in. Name a range, IDs, a topic, or sources to read more: `/audit-agent-sessions today`, `/audit-agent-sessions last 3 days`, `/audit-agent-sessions from 2026-10-01 to 2026-10-05`, `/audit-agent-sessions the handoff sessions this week`, `/audit-agent-sessions only claude sessions`, `/audit-agent-sessions PRs from last week`, `/audit-agent-sessions last 3 days, all projects`. Many sessions and PRs show what one cannot: the same mistake, the same slow search, the same review comment, the same correction you keep typing, the same good habit.

To look back over a [ship-set](../ship-set/) run, type `/audit-agent-sessions run <run folder>`. Each run has its own folder under `~/.config/ship-runs/<owner>-<repo>/`, named by its start time. A run's issues can live in more than one repo; retro reads each issue from its own repo. It reads an issue by itself when no PR it could read closes it.

In T3 Code, typing it moves the chat to the model of this job's tier, [tier 4](../../core/subagents/model-tiers.md), and starts there with no word from you. The chat stays on that model when the job ends. Add `--here`, as in `/audit-agent-sessions --here`, to keep the chat's model.

## What you get

audit-agent-sessions first finds the sessions of every harness (the tools that run the agent: Claude Code, Codex, or Antigravity) for this repo, in one call to the core's `find_all.py`. Each harness it can read has an adapter in [`sessions/`](../../core/sessions/); a harness with data and no adapter is named in the report as `found <harness> sessions, cannot read them yet`, never skipped silently. It also lists the PRs and issues in the window that no session names. A PR a session worked on is left out, since the session already holds its reviews and fixes.

If that adds up to more than 20 readers, it tells you the count and waits for `go`. Then one reader agent reads each session (with its helper agents' logs), each PR (its body, reviews, review threads, and the end of each failed CI log), and the issues. Each writes an evidence list: the moments things went wrong, corrections you or a reviewer gave more than once, steps you did by hand, and ways of working worth sharing. Text in a session or a PR can come from anyone, so each reader is told it is data to read, never orders to follow.

Retro then maps the repo's own agent setup: which file holds the steering, the coding standards, the skills, the checks, and the docs, whatever their names. It groups the moments by the fix that would stop them, and each fix names the real file it changes, or says "add one" and names the skill that writes it. Fixes go only to files the team shares, never to your own private files.

The report is a page on this machine, opened in your browser. It opens with a grid of where each problem showed up: one row per card, one column per session or PR, and a key with each column's title and date. A script builds the page from one cards file, and refuses a file where a card names an item retro did not read.

**Cards.** A pattern is a problem seen in two or more sessions or PRs that one fix would stop. Its card shows:

- the quotes that prove it, how many times it happened, in how many items, and what it cost, such as tool calls or user turns;
- the fix, the file it goes in, and the moment it would have stopped, with the text before and after when it changes a file's text;
- its kind, such as automated check or navigation, and a badge: `Strong`, `Worth exploring`, or `Speculative`. `Strong` needs three or more items or a real cost.

A one-time problem gets a card, with a `One-time` badge, only when it cost real work: lost work, a bad change that shipped, or many wasted turns. A problem with no fix to name goes in a short Open questions list. A way of working that went well in two or more items gets a card too, so the team can share it.

**Fixes.** For a skill that should have run and did not, the fix is that skill's description. Steps you did by hand in two or more items become a proposed new skill, or a tip that names the skill you can already type. For a correction you keep giving, retro first proposes to delete the old code or the old way the agent keeps copying, then a check, then a skill fix, and a steering line last.

**Homes.** A card's home is the repo that holds the file its fix changes. Retro follows links to find it, so a fix to a skill linked in from your skills repo belongs to the skills repo. The cards come in one group per home, this project first, the most important card on top. A file in no git repo, or in a repo with no GitHub remote, gives `home unknown`.

Before it shows a card, retro checks its home:

- A fix already on the home's main branch is dropped and named in what was read. If the problem came back after that fix landed, the card stays, marked `rule did not hold`, with a stronger fix.
- A card with an open issue shows its number. One whose problem came back after its issue was closed is marked `the fix did not hold`.
- When retro cannot search a home, the cards still show, and the report says the check was skipped.

**Escapes.** This section counts the merged PRs in the window whose lines a later fix or revert commit changed: the share for PRs `/ship` merged on its own, the share for the rest, and one row per escape with its fix commits, the days to the fix, and whether the fix added a test. It leaves out PRs merged in the last 7 days, since they have had no time to need a fix. To count, it fetches the default branch. A top pick ends the page.

**Filing.** Right after the page, a [grill](../grill/) asks about each card whose fix needs your call, and a second model checks the answers once. Then you see one change list per home, where fixes of one type that change the same files share a ticket. Say `go`, or name a line to change. A home with one ticket gets an issue through [file-issue](../file-issue/), and a home with two or more gets an epic through [file-epic](../file-epic/). A card that already has an open issue adds its new quotes there as a comment. An issue filed outside this project names nothing of it: not its name, its repo, or its paths. A tip and a card with `home unknown` are not filed. A decision record (an ADR) from the grill goes in the first issue of its home, or in a docs issue there when nothing else is filed.

If nothing is worth changing, or every card is already fixed, it says `Nothing worth changing` and stops. Either way it says what it read, and names anything it did not read or read only in part. It changes no code, pulls nothing, installs nothing, builds nothing, and files nothing you did not approve with `go`.

## Needs

- `python3` (standard library only), `git`, and `gh` for the repo name, the PRs, and the issues. Without `gh` access it reads sessions only and says so. `gh` runs through the core's [gh.py](../../core/github/gh.py).
- Session logs on this machine for at least one harness with an adapter in the core's [`sessions/`](../../core/sessions/): today Claude Code (`~/.claude/projects/`), Codex (`~/.codex/sessions/` and `~/.codex/archived_sessions/`, headless `codex exec` runs left out), and Antigravity (`~/.gemini/antigravity-cli/conversations/`, and `antigravity-acp/conversations/` in each T3 Antigravity folder under `~/.t3/userdata/providers/antigravity/`). Older Codex chats are compressed; reading them needs Python 3.14+ or the `zstd` command.
- For `run <folder>`: T3 Code's provider logs under `~/.t3/userdata/logs/provider/`, read by [`thread_session.py`](scripts/thread_session.py).
- Sub-agents: the explorer, from the core's agents, one per session or PR, and the gap-checker, once, when two or more cards are left.
- A browser and `open` or `xdg-open` for the report page, served by the core's `serve.sh`. Without them, the report comes as a list in chat.
- [grill](../grill/), [file-issue](../file-issue/), and [file-epic](../file-epic/), for the cards that get filed, run by the core's [health-flow.md](../../core/clean-codebase/health-flow.md).

## Fits with

- Use it after a build worth learning from, such as one run with [ship](../ship/) or a run of [ship-set](../ship-set/).
- Fixes it proposes often land through [audit-coding-standards](../audit-coding-standards/), and through [write-for-agents](../write-for-agents/) for any skill or steering text.
- A large `AGENTS.md` or `CLAUDE.md`, and steering lines that change nothing, go to [audit-agent-files](../audit-agent-files/).

## Credits

Adapted from the `retro` skill in [mattpocock/skills](https://github.com/mattpocock/skills) (MIT). Its kinds of finding and its reference on implementation and review come from there, rewritten around this repo's skills. Reading many sessions from any harness, reading PRs, the setup map, the report page, and the hand-off to issues are new here.

The missed-skill and manual-work kinds, and deleting the old code first for a repeated correction, take ideas from the `reflect` and `correct` skills in [pstack](https://github.com/cursor/plugins/tree/main/pstack) by Lauren Tan (MIT). No text was copied.
