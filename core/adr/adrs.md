# ADRs

An ADR (architecture decision record) is a file in `docs/adr/` that records one decision, made at one time, and why. Every skill that decides, plans, reviews, or audits work reads ADRs by this file.

## Defaults, not vetoes

An active ADR is a default. Work follows it unless the user overturns it, so no decision drifts away unseen. It never binds later work forever: a step that meets an ADR in its way shows the user the ADR, its decision, and its old reason, and the user keeps it or overturns it. A skill never overturns an ADR on its own. An open issue's `## Docs to write` entry is a decision not built yet, and counts as an active ADR here.

## Template

ADRs live in `docs/adr/` and use sequential numbering: `0001-slug.md`, `0002-slug.md`, etc. Scan `docs/adr/` for the highest existing number and increment by one.

```md
# {Short title of the decision}

{1-3 sentences: what's the context, what did we decide, and why.}
```

That's it. An ADR can be a single paragraph. The value is in recording *that* a decision was made and *why*, not in filling out sections.

Only include these when they add genuine value. Most ADRs won't need them.

- A `status:` line in frontmatter, per § Status, when the ADR is not plain `accepted`.
- **Considered Options**: only when the rejected alternatives are worth remembering
- **Consequences**: only when non-obvious downstream effects need to be called out

## When to offer an ADR

All three of these must be true:

1. **Hard to reverse**: the cost of changing your mind later is meaningful
2. **Surprising without context**: a future reader will look at the code and wonder "why on earth did they do it this way?"
3. **The result of a real trade-off**: there were genuine alternatives and you picked one for specific reasons

If a decision is easy to reverse, skip it: you'll just reverse it. If it's not surprising, nobody will wonder why. If there was no real alternative, there's nothing to record beyond "we did the obvious thing."

### What qualifies

- **Architectural shape.** "We're using a monorepo." "The write model is event-sourced, the read model is projected into Postgres."
- **Integration patterns between contexts.** "Ordering and Billing communicate via domain events, not synchronous HTTP."
- **Technology choices that carry lock-in.** Database, message bus, auth provider, deployment target. Not every library: just the ones that would take a quarter to swap out.
- **Boundary and scope decisions.** "Customer data is owned by the Customer context; other contexts reference it by ID only." The explicit no-s are as valuable as the yes-s.
- **Deliberate deviations from the obvious path.** "We're using manual SQL instead of an ORM because X." Anything where a reasonable reader would assume the opposite. These stop the next engineer from "fixing" something that was deliberate.
- **Constraints not visible in the code.** "We can't use AWS because of compliance requirements." "Response times must be under 200ms because of the partner API contract."
- **Rejected alternatives when the rejection is non-obvious.** If you considered GraphQL and picked REST for subtle reasons, record it; otherwise someone will suggest GraphQL again in six months.

## Status

The `status:` line sits in the frontmatter at the top of the ADR. It holds one or more parts joined by `; `, as `amends ADR-0042; superseded by ADR-0069`. Each part starts with one of these words:

- `proposed`: not decided yet. Not active.
- `accepted`, or no `status:` line: decided. Active.
- `deprecated`: it no longer holds, and nothing takes its place. Not active.
- `superseded by ADR-NNNN`: a newer ADR replaces it whole. Not active. The newer one's line holds `supersedes ADR-MMMM`.
- `amends ADR-NNNN` and `amended by ADR-NNNN`: the newer ADR changes part of the older one. Both stay active, and the older one is read with its amendments.
- `replaces "<part>" in ADR-NNNN`: the newer ADR takes the place of the named part of the older one, whose other parts stay active.

A part that starts with an unknown word counts as active, so nothing is skipped unseen.

## Reading the active ADRs

1. No `docs/adr/` folder, or no ADR in it: skip every ADR check and say nothing about it.
2. Read each `docs/adr/*.md`. An ADR with a part that starts with `proposed`, `deprecated`, or `superseded` is not active; every other ADR is active.
3. Keep each active ADR whose decision is about the work: it names a file the work touches, its folder, or the part the file belongs to.
4. Join each kept ADR with the active ADRs that change part of it, read from both ends: an `amended by` on it, and an `amends` or `replaces` on another ADR that names it. Give the decision as the newest of them leaves it, with the clauses of the older one that still hold; an ADR folded into a kept ADR this way gets no line of its own. An ADR that `supersedes` another stands on its own line, since step 2 dropped the one it replaced.

Done when each kept ADR has one line, `<path>[, <changing path>...] | <the decision in force, one sentence> | <its reason, one sentence>`.

## Overturning an ADR

The user overturns an ADR; a skill only shows the choice. An overturn is two doc changes, shipped with the work that makes them true:

- A new ADR, `docs/adr/<next>-<slug>.md`, whose `status:` line names the old one: `supersedes ADR-NNNN` when it replaces the whole decision, `amends ADR-NNNN` or `replaces "<part>" in ADR-NNNN` when it replaces part.
- An edit to the old ADR's `status:` line alone: `superseded by ADR-<new>`, `amended by ADR-<new>`, or `deprecated` when no new decision takes its place, with no new ADR then.

The old ADR's body stays word for word: it is the record of what was decided then and why. An open issue's `## Docs to write` entry overturned before it ships is edited in the issue instead: text that never shipped needs no superseded ADR.

## Stages

Each stage reads its own part below, and § Reading the active ADRs with it.

### Deciding

For a grill and the tickets it files.

- Before the first question, read the active ADRs and the open issues' `## Docs to write` entries about the work, per § Reading the active ADRs.
- A question whose answer would go against one says so: the ADR, its decision, and its old reason, and asks whether that reason still holds. Keeping it is one option, overturning it another.
- Overturned: the new ADR's full text and the old ADR's `status:` edit join the settled list, then go under the ticket's `## Docs to write`, one `###` entry each. With no code to follow, they ship in a docs PR.
- A ticket names each active ADR about its area under Context `ADRs:`.

### Planning

For a plan.

- Read the active ADRs apart from the repo rules, per § Reading the active ADRs, with the `## Docs to write` entries of other open issues in the area.
- The plan follows each one. Work that goes against an active ADR the issue does not mention, in its text or its `## Docs to write`, is a big fork for the user: keep the ADR and plan around it, or overturn it, asked with the ADR, its decision, and its old reason.
- An overturn the issue names, or the user picks, is planned per § Overturning an ADR, as `Docs` lines: the new ADR, and the edit to the old ADR's `status:` line.

**Approval comment.** When the user overturned an ADR in the plan, post one short comment on the linked issue once the plan is approved, so a review of the PR finds the approval in its task. An overturn the issue already named needs none. One line per approved overturn:

```bash
gh issue comment <n> --repo <owner/repo> --body "ADR reversals approved in the plan:
- ADR-NNNN <title>: <superseded by ADR-<new>, amended by ADR-<new>, or deprecated>; <the user's reason, one clause>"
```

The comment fails, as on a network error or a missing permission: print its error line, then `PR review will not see the approval until this comment is posted.`, put the command on the clipboard with `../copy.sh`, the script in the folder above this file, called by its absolute path, and keep the approved plan.

### Reviewing

For a review of a PR and a check of review findings. Read the active ADRs on `origin/<base>` per § Reading the active ADRs, with the PR's changed files as the work, so a PR that edits an ADR does not grade itself. The task is the linked issue with its comments and its epic, else the PR body. A PR that goes against an active ADR:

- The task asks for the overturn, and the PR carries it per § Overturning an ADR: the old ADR's `status:` edit, plus the new ADR unless the old one is only `deprecated`. Allowed, no finding.
- The task asks for it, and the PR lacks the `status:` edit, or the new ADR a new decision needs: a Missing finding on the Scope axis, naming the ADR and what the PR lacks.
- The task does not ask for it: a Creep finding on the Scope axis, drift from the ADR, quoting its decision.

An edit to an ADR the task did not ask for, and an edit to an old ADR beyond its `status:` line, is Creep too.

### Auditing

For a codebase audit and its helpers.

- An ADR settles a find only while its reason still holds: check the reason against the code as it is now. It holds: no row. It stopped holding: the find is a row, and its reason names the ADR and why its reason no longer holds, so the user can overturn it.
- An active ADR the code disagrees with is a row whose `choice` is true: fix the code that drifted, or supersede or deprecate the ADR per § Overturning an ADR. Its advice never rewrites the old ADR's body.
