# audit-agent-files

Sweeps a repo's agent files line by line and shows which lines to cut, which a program should own, and which files no agent opened. After your go it files a ticket for each fix. It edits no text.

## Use it when

Your `AGENTS.md`, rules, skills, and docs keep growing, and you want to know what to cut. Type `/audit-agent-files` (`$audit-agent-files` in Codex) in the repo. It counts reads over the last 30 days; name another window any way you like: `/audit-agent-files last 60 days`. Add `check globals too` and it also sweeps the repo your global skills and rules link to, with its own report and its own tickets there: `/audit-agent-files check globals too`.

In T3 Code, typing it moves the chat to the model of this job's tier, [tier 4](../../core/subagents/model-tiers.md), and starts there with no word from you. The chat stays on that model when the job ends. Add `--here`, as in `/audit-agent-files --here`, to keep the chat's model.

## What you get

A report page in your browser with four kinds of row:

- **Repeats the code.** A line that only says what the code or a file name already shows, or a line the code now contradicts. A README that no longer matches its skill shows up here.
- **A program owns it.** A rule a script, a blocking hook, CI, or a lint setting already checks, so the line can go once the program's error says the fix. A rule with a fixed shape that no program checks yet gets a row asking for a check. A check whose error does not say what to change gets a row of its own, as `scripts/hook-lines.sh` and its bare `bad hook line`. A hook that only shows the agent the same text again does not count as a check.
- **Needs judgment.** Most such lines stay and make no row. Three kinds do: a steering line that changes nothing, an `AGENTS.md` or `CLAUDE.md` grown too large, and an ADR that no longer earns its place.
- **Never opened.** A doc no session opened in the window. You decide whether it stays; no rule deletes it.

Each row's reason gives the read count of the files it names, from Claude Code, Codex, and Antigravity sessions, and for a skill's file how often that skill ran: `read 4 times in 30 days (claude, codex, antigravity); skill demo ran 3 times`. A read counts through a skill link, a worktree, a helper agent, or a shell `cat`, `head`, or `sed -n`. A file that loads in every project, as a linked skill and the core files it names, counts sessions from every project. `AGENTS.md`, `CLAUDE.md`, rules, hooks, and agent files never show as never opened, since they load without a read. A harness whose logs it could not read is listed under Not checked.

An ADR gets a row when it repeats the code, `CODING_STANDARDS.md`, or `CONTEXT.md`, when it fails the deletion test (without it, no agent would make a wrong choice), when the code contradicts it, or when an old `status:` line marks it proposed, deprecated, or superseded. You always decide: edit it in place, delete it, or fix the code that drifted. A README is never a row to cut. A rule in an ADR or a README can still get a row asking for a check, and the line stays.

Then it asks about the rows that need you through [grill](../grill/), prints one change list, and after your `go` files the tickets, two or more under an epic. It changes no file in the repo. The one write is a line in the Run table at `~/.agents/artifacts/codebase/runs-<owner>-<repo>.md`, so the next run knows what is new.

## Needs

- `python3` and `git`, for the read count in [read_count.py](scripts/read_count.py).
- Session logs of at least one harness: Claude Code, Codex, or Antigravity.
- `gh`, signed in, for the tickets. Without it the run stops at the change list.
- An agent that can start subagents, for `text-judge`, which reads about ten files at a time.
- The core: [clean-codebase](../../core/clean-codebase/) builds the page and runs the filing.

## Fits with

- [audit-agent-sessions](../audit-agent-sessions/) looks back over sessions; this skill looks at the files themselves.
- [audit-tech-debt](../audit-tech-debt/) runs the same flow on code.
- Calls [grill](../grill/), [file-epic](../file-epic/), and [file-issue](../file-issue/).
