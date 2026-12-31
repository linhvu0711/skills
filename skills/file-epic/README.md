# file-epic

Cuts a large piece of work into a phased GitHub epic: one parent issue, native sub-issues, and native blocked-by edges. You approve the breakdown in chat before anything is created.

## Use it when

The work is settled, and its parts can ship on their own. Type `/file-epic` in the same chat (`$file-epic` in Codex). If the work has one goal, at any size, it says so and points you back to file-issue. A health skill, such as audit-tech-debt or audit-agent-sessions, that hands it two or more small tickets skips that check, so they still get a parent issue.

## What you get

First, a breakdown in chat: phases, and per ticket a title, type, size, Difficulty, blocked-by list, and one line of what it delivers. Each ticket is a thin vertical slice that can be verified alone. Before it keeps a stand-in, like sample data, a typed-in version, or a button that does nothing yet, it tries to cut the tickets so none is needed. Each one left shows in the breakdown on a `Leaves` line with the later ticket that removes it. The code marks it with a comment, `Stand-in until #7:`, and #7 is done only when a search for that comment finds nothing. The last code ticket checks for any mark left behind. A ticket's Steps copy the way the repo's Standard (`CODING_STANDARDS.md`) names for each job, and point at the nearest pattern in the code only when the Standard has no rule for it. Each code ticket gets its difficulty label and lines; a task gets none. The type, size, difficulty, `ready-to-build`, and `manual` labels go to the Label store on this computer, not on the issue. Work outside the repo, like an account or a key, is its own `task` ticket, never a note, and [complete-task](../complete-task/) drives it. It ends with three questions about granularity, edges, and splits, and loops on your changes until you say `go`.

Then the parent and every sub-issue are created in phase order, titled the way the repo titles its own issues, with the edges wired, with no assignee unless you name one, and the parent body rewritten with real numbers. When the work started as a `seed`, that issue becomes the parent: same number, new body, nothing closed. An issue you name to cut becomes the parent; a ticket inside an epic stays its first piece, and the new pieces join the same epic. Before it creates anything, it searches open and closed issues. A closed issue on the same work does not stop it: the parent links it on its Related line, so work that came back keeps its history. Doc text agreed in a [grill](../grill/) (a glossary entry, an ADR) goes on the first sub-issue whose code makes it true, so it lands in that PR:

```
https://github.com/acme/shop/issues/40
#41 [feat] Team entity with create and list · M: about 60 lines, 3 files · phase 1
#42 [task] Create the Stripe Connect account · task · phase 1
...
Free to start now: #41
Yours: #42 Stripe Connect account, #50 live invoice
```

Every ticket is written for a stranger with neither the chat nor your machine: code in Context as permalinks, and no local paths or session words. Name another repo in the chat and it searches and files there. The tickets name nothing of the repo you ran it in.

Over 12 tickets, it proposes splitting into several epics first.

A `perf` ticket's body now carries a `Baseline:` line (the number, its median, spread, run count, command, and machine) and a `Target:` line, so the number reaches the plan and the PR.

## Needs

- `gh`, signed in, on a repo with sub-issues and issue dependencies.
- `python3`, for the core's [title_facts.py](../../core/github/title_facts.py), which reads the repo's title rules and recent titles from GitHub each time.
- Readers for the lookup round, per the reader job in `../../core/subagents/facts.md`, with the web for a task's platform docs (Codex reads the files itself).
- A clipboard tool, optional, for the parent URL, through [copy.sh](../../core/copy.sh): macOS, Linux, or Windows. With none, it says the copy was skipped.
- From the core: [issue-rules.md](../../core/github/issue-rules.md), which every sub-issue follows, and [titles.md](../../core/github/titles.md), the title's shape.

## Fits with

- Fed by [grill](../grill/). [file-issue](../file-issue/) sends work whose parts ship on their own here, and this skill sends one-goal work back, at any size.
- Its phases are built in order by [make-plan](../make-plan/) and [ship](../ship/), several tickets or the whole epic as one plan and one PR.

## Credits

Adapted from the `to-tickets` skill in [mattpocock/skills](https://github.com/mattpocock/skills) (MIT). The structure and some sentences come from there, rewritten around this repo's skills. The closed-issue search before filing comes from the triage dedupe of `automations/benny` in pstack, in [cursor/plugins](https://github.com/cursor/plugins/tree/main/pstack). Idea only; none of the text.
