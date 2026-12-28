# capture

Files a raw idea or a bug you just noticed as a small GitHub issue, so it isn't lost. No diagnosis, no plan, no type.

## Use it when

Something crossed your mind and you want it parked in ten seconds. Type `/capture` followed by the thing (`$capture` in Codex), or say "capture this", "park this", "log this bug", "track this for later". Add `p0` to `p3` or a word like "urgent" if you want a priority label; it goes in the Label store on this computer. When you want a real, typed ticket, use [file-issue](../file-issue/) instead.

## What you get

One issue, titled the way the repo titles its own, and one line back with its URL (also on your clipboard):

```
Captured: https://github.com/acme/shop/issues/88 (on your clipboard)
```

It is a seed (an idea nobody has decided to do) or a bug (something seen broken today). The body holds your words, the facts already in the chat, and a status line that says it is not triaged. Its label, `seed` or `bug`, goes in the Label store on this computer, not on the issue. It gets no assignee unless you name one. A bug also gets a Repro: the commands the chat ran, what failed, and how often when the chat measured it, or `Not known yet.` The body is written for a stranger with neither the chat nor your machine: code as permalinks, errors verbatim, screenshots uploaded, and no local paths, throwaway IDs, or session words. The title follows the repo's written title rule, else the shape most of its recent issues share, else `[seed] …` or `[bug] …`. When that shape has no place for the word, only the label says `seed` or `bug`. Before it files, it searches open and closed issues. An open one on the same thing stops it; a closed one does not, and the new issue links it in Context as `Related: #<n> (closed)`, so a bug that came back keeps its history. Name another repo in the chat, or let a skill such as audit-agent-sessions name it, and it files there, with the title shape and the duplicate search of that repo. It asks at most one question, "Which repo?", and only when it can't tell.

A `perf` ticket's body now carries a `Baseline:` line (the number, its median, spread, run count, command, and machine) and a `Target:` line, so the number reaches the plan and the PR.

## Needs

- `gh`, signed in. Screenshots need `--attach` on `gh issue create` (see `gh issue create --help`); without it the issue is still filed, with a sentence in place of each screenshot.
- `python3`, for the core's [title_facts.py](../../core/github/title_facts.py), which reads the repo's title rules and recent titles from GitHub each time.
- A clipboard tool, optional, for the URL, through [copy.sh](../../core/copy.sh): macOS, Linux, or Windows. With none, it says the copy was skipped.
- From the core: [issue-rules.md](../../core/github/issue-rules.md), which owns the label names and the rules for writing for a stranger, and [titles.md](../../core/github/titles.md), which picks the title's shape.

## Fits with

- A seed grows up through [grill](../grill/) (`/grill #88`). A bug becomes a `fix` ticket through [triage](../triage/) or [file-issue](../file-issue/), which rewrite the `[bug]` into the ticket in place.
- Called by [file-issue](../file-issue/) when the chat holds only a loose idea or a bug with no agreed fix, by [ready-pr](../ready-pr/) and [validate-pr-reviews](../validate-pr-reviews/) for each `fix later` finding, and by [build-in-cloud](../build-in-cloud/) to file a bug.
- Named by [audit-coding-standards](../audit-coding-standards/).

## Credits

This skill was written for this repo. The closed-issue search before filing comes from the triage dedupe of `automations/benny` in pstack, in [cursor/plugins](https://github.com/cursor/plugins/tree/main/pstack). Idea only; none of the text.
