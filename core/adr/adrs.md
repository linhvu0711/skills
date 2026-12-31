# ADRs

An ADR (architecture decision record) is a file in `docs/adr/` that records one decision in force and why. ADRs are living files: when a decision changes, edit its ADR in place; when it stops applying, delete the file. Git history keeps past versions, so no `amends`, `replaces`, `superseded`, or `deprecated` file stays on disk; a repo that still has some is not pruned yet. Every skill that decides, plans, reviews, or audits work reads ADRs by this file.

## Defaults, not vetoes

An active ADR is a default. Work follows it unless the user overturns it, so no decision drifts away unseen. It never binds later work forever: a step that meets an ADR in its way shows the user the ADR, its decision, and its reason, and the user keeps it or overturns it. A skill edits or deletes an ADR only when the user approved it in the task or the plan. An open issue's `## Docs to write` entry is a decision not built yet, and counts as an active ADR here.

## Template

ADRs live in `docs/adr/` and use sequential numbering: `0001-slug.md`, `0002-slug.md`, etc. Scan `docs/adr/` for the highest existing number and increment by one.

```md
# {Short title of the decision}

{1-3 sentences: the context, the decision, and the non-obvious reason or hidden constraint behind it.}
```

That's it. An ADR can be a single paragraph. It states only the non-obvious reason or constraint, and leaves out behavior that the code or another file already shows.

A new or edited ADR has no `status:` frontmatter: a file in the folder is in force. An edit removes the line from an old one.

Only include these when they add genuine value. Most ADRs won't need them.

- **Considered Options**: only when the rejected alternatives are worth remembering
- **Consequences**: only when non-obvious downstream effects need to be called out

## When to offer an ADR

Run the **deletion test**. Offer or keep an ADR only when both hold:

1. **Its absence misleads.** Without it, a fresh agent would undo a deliberate choice, suggest a rejected option again, or break a hidden constraint.
2. **Nothing else stops that mistake.** The code, a short comment, `CONTEXT.md`, and a one-line `Why:` in `CODING_STANDARDS.md` each leave it open.

### What qualifies

Each of these still has to pass the deletion test:

- **Constraints not visible in the code.** "We can't use AWS because of compliance requirements." "Response times must be under 200ms because of the partner API contract."
- **Rejected alternatives when the rejection is non-obvious.** If you considered GraphQL and picked REST for subtle reasons, record it; otherwise someone will suggest GraphQL again in six months.
- **Deliberate deviations from the obvious path.** "We're using manual SQL instead of an ORM because X." Anything where a reasonable reader would assume the opposite and "fix" it.
- **Boundary and scope decisions.** "Other contexts reference a customer by ID only, because Customer data falls under a deletion law." The explicit no-s are as valuable as the yes-s.
- **A shape or technology whose reason the code cannot show.** "Ordering and Billing communicate via domain events, because Billing is offline for an hour each night." The code shows the events; the ADR holds the reason.

## Reading the active ADRs

1. No `docs/adr/` folder, or no ADR in it: skip every ADR check and say nothing about it.
2. Read each `docs/adr/*.md`. Each file is active, except a legacy file whose `status:` line has a part, split at `; `, that starts with `proposed`, `deprecated`, or `superseded`: skip it.
3. Keep each active ADR whose decision is about the work: it names a file the work touches, its folder, or the part the file belongs to.
4. A legacy `amends`, `amended by`, or `replaces` line links two active ADRs: read the pair as one decision, the newer one winning where they differ, and give it one line.

Done when each kept ADR has one line, `<path>[, <changing path>...] | <the decision in force, one sentence> | <its reason, one sentence>`.

## Overturning an ADR

The user overturns an ADR; a skill only shows the choice. An overturn is one doc change, shipped with the work that makes it true:

- **The decision changes**: edit the ADR in place, so it states the decision now in force and its reason. The file keeps its name, so links to it hold.
- **The decision stops applying**: delete the file, and fix each link to it in the same change.

An edit to a legacy ADR that others amend also takes in the parts of them still in force. What it took in leaves those files, and a file left with nothing is deleted. The task or the plan names each of those files too.

An open issue's `## Docs to write` entry overturned before it ships is edited in the issue.

## Stages

Each stage reads its own part below, and § Reading the active ADRs with it.

### Deciding

For a grill and the tickets it files.

- Before the first question, read the active ADRs and the open issues' `## Docs to write` entries about the work, per § Reading the active ADRs.
- A question whose answer would go against one says so: the ADR, its decision, and its reason, and asks whether that reason still holds. Keeping it is one option, overturning it another.
- Overturned: the ADR's full new text, or its deletion, joins the settled list, then goes under the ticket's `## Docs to write` as one `###` entry. With no code to follow, it ships in a docs PR that closes an issue holding that entry.
- A ticket names each active ADR about its area under Context `ADRs:`.

### Planning

For a plan.

- Read the active ADRs apart from the repo rules, per § Reading the active ADRs, with the `## Docs to write` entries of other open issues in the area.
- The plan follows each one. Work that goes against an active ADR, with no overturn of it under the issue's `## Docs to write`, is a big fork for the user: keep the ADR and plan around it, or overturn it, asked with the ADR, its decision, and its reason.
- An overturn under the issue's `## Docs to write`, or one the user picks, is planned per § Overturning an ADR, as one `Docs` line: the edit in place, or the deletion.

**Approval comment.** When the user overturned an ADR in the plan, post one short comment on the linked issue once the plan is approved, so a review of the PR finds the approval in its task. An overturn already under the issue's `## Docs to write` needs none. One line per approved overturn:

```bash
gh issue comment <n> --repo <owner/repo> --body "ADR reversals approved in the plan:
- ADR-NNNN <title>: <edited to <the new decision, one clause>, or deleted>; <the user's reason, one clause>"
```

The comment fails, as on a network error or a missing permission: print its error line, then `PR review will not see the approval until this comment is posted.`, put the command on the clipboard with `../copy.sh`, the script in the folder above this file, called by its absolute path, and keep the approved plan.

### Reviewing

For a review of a PR and a check of review findings. Read the active ADRs on `origin/<base>` per § Reading the active ADRs, with the PR's changed files as the work, so a PR that edits or deletes an ADR does not grade itself. The task is the linked issue with its comments and its epic, else the PR body. Only two things ask for an overturn: an entry under the linked issue's `## Docs to write`, or an approval comment (§ Planning). A PR body never does.

- The task asks for the overturn, and the PR carries the edit or the deletion: allowed, no finding.
- The task asks for it, and the PR lacks the edit or the deletion: a Missing finding on the Scope axis, naming the ADR and what the PR lacks.
- The PR goes against an active ADR and the task does not ask for it: a Creep finding on the Scope axis, drift from the ADR, quoting its decision.
- The PR edits or deletes an ADR and the task does not ask for it: a Creep finding on the Scope axis, naming the ADR.

### Auditing

For a codebase audit and its helpers.

- An ADR settles a find only while its reason still holds: check the reason against the code as it is now. It holds: no row. It stopped holding: the find is a row, and its reason names the ADR and why its reason no longer holds, so the user can overturn it.
- An active ADR the code disagrees with is a row whose `choice` is true: fix the code that drifted, or edit or delete the ADR per § Overturning an ADR.
