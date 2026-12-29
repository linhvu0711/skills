# file-issue

Turns what the conversation already settled into one typed, sized GitHub issue that an agent can pick up cold. No interview.

## Use it when

You've talked a piece of work through, a feature, a fix, a refactor, and it's ready to be written down as a ticket. Type `/file-issue` (`$file-issue` in Codex). If the chat holds only a loose idea, or a bug nobody has decided how to fix, it files it through [capture](../capture/) as a seed or a bug, and tells you in one line what a real ticket still needs. A skill that sends the line `No capture.` gets the gaps listed in chat instead, so it can ask you and try again. If the work is agreed but one fact is missing, like what an empty list shows or which repo, it lists the gaps as questions and stops. [grill](../grill/) closes them, or [triage](../triage/) for a bug whose cause is unknown.

## What you get

One issue titled the way the repo titles its own: by its written rule, else in the shape most of its recent issues share, else as `[feat] Export orders as CSV`. It gets a type label, as `type/feat`, and a size label from XS to XXL in the Label store on this computer, so a title with no type word loses nothing, a guess of its changed lines, and a body with What to build, Done when (checkboxes, observable from outside the code), Scope, and Context. It gets no assignee unless you name one. XS and S tickets whose every step is already known also get Steps with `file:line` and the `ready-to-build` label, so a planner can trust them as they are. The last step says how to prove the change: a command, an existing test, or a new test when the shared [test rules](../../core/coding-standards/test-rules.md) give the change one. Done when lists every case and says nothing about tests, since the plan picks them. A step that copies code copies the way the repo's Standard (`CODING_STANDARDS.md`) names for that job. It points at the nearest pattern in the code only when the Standard has no rule for it. Work of any size with one goal is one issue; work whose parts can ship on their own goes to [file-epic](../file-epic/) instead. It also gets a difficulty label, easy, medium, or hard, from two questions: how much the builder must work out, and how far a wrong build reaches. The answers go under Context; the level sets the effort of its `/ship` thread. Human work in a platform (make an account, get a key) becomes a `task` ticket labelled `manual`. Every ticket is written for a stranger with neither the chat nor your machine: code in Context as permalinks, errors and evidence in the issue, and no local paths or session words. Before it files, it searches open and closed issues. Name another repo in the chat, or let a skill such as audit-agent-sessions name it, and it files there: it reads that repo's title rules and titles, searches that repo's issues, and the issue names nothing of the repo you ran it in. A closed issue on the same work does not stop it: the new issue links it on its Related line, so a bug that came back keeps its history.

You get one line back, with the URL on your clipboard:

```
https://github.com/acme/shop/issues/42 · M: about 60 lines, 3 files · feat
```

When it files through capture, you get two lines back instead:

```
Captured: https://github.com/acme/shop/issues/88 (on your clipboard)
Not a ticket yet: what must Retry do after a 500?
```

A `perf` ticket's body now carries a `Baseline:` line (the number, its median, spread, run count, command, and machine) and a `Target:` line, so the number reaches the plan and the PR.

## Needs

- `gh`, signed in.
- `python3`, for the core's [title_facts.py](../../core/github/title_facts.py), which reads the repo's title rules and recent titles from GitHub each time.
- Readers for the lookup round, per the reader job in `../../core/subagents/facts.md` (Codex reads the files itself).
- A clipboard tool, optional, for the URL, through [copy.sh](../../core/copy.sh): macOS, Linux, or Windows. With none, it says the copy was skipped.
- From the core: [issue-rules.md](../../core/github/issue-rules.md) (gate, types, body template, labels), [titles.md](../../core/github/titles.md) (the title's shape), and [size.md](../../core/sizing/size.md), the size ruler.

## Fits with

- Fed by [grill](../grill/). Called by [triage](../triage/) as its last step.
- Turns a `[bug]` or a `seed` from [capture](../capture/), any bug or seed issue the chat names, into the ticket in place: same number, new title and body. Nothing new is opened and nothing is closed.
- Puts doc text that a [grill](../grill/) agreed on (a glossary entry, an ADR) under `## Docs to write`, so it lands in the PR that ships the code.
- Sends work whose parts can ship on their own to [file-epic](../file-epic/).
- Sends a loose idea, or a bug with no agreed fix, to [capture](../capture/).
- Its tickets go to [make-plan](../make-plan/) and [ship](../ship/). The type, size, difficulty, `ready-to-build`, and `manual` labels go to the Label store, `../../core/github/label_store.py`, which they read.

## Credits

The idea of turning a conversation into agent-ready tickets comes from the `to-tickets` and `to-spec` skills in [mattpocock/skills](https://github.com/mattpocock/skills) (MIT). Thanks. No text was copied. The closed-issue search before filing comes from the triage dedupe of `automations/benny` in pstack, in [cursor/plugins](https://github.com/cursor/plugins/tree/main/pstack). Idea only; none of the text.
