# ADRs are defaults, not vetoes

An active ADR records a decision made at that time and why, not a rule that binds later work forever. All ADR guidance now lives in one Core file, `core/adr/adrs.md`, covering format, status lifecycle, reading active ADRs, and each stage's rules, in place of scattered skill lines and `skills/grill/references/ADR-FORMAT.md`. Skills follow active ADRs by default to stop silent drift, surface conflicts for the user to decide during grilling, planning, and audits, and let PR review accept an intentional reversal when the PR's task asks for it and the PR updates the old ADR's status and adds the new ADR.

## Considered options

- Keep ADR rules scattered across each skill and leave `ADR-FORMAT.md` in `grill`: rejected because `CODING_STANDARDS.md` puts files read by two or more skills in `core/`, and scattered rules drift apart.
- Let any PR supersede an ADR without task approval: rejected because a builder could override a past decision on its own.
- Block every PR that conflicts with a base ADR and make a human waive it: rejected because every planned reversal would trigger a false blocker.

## Consequences

- `skills/grill/references/ADR-FORMAT.md` moves into `core/adr/adrs.md`, and `THIRD_PARTY_NOTICES.md` lists `core/adr/adrs.md` under `mattpocock/skills`.
- When the user overturns an unmentioned ADR during `/make-plan`, on `go` the planner posts one short comment on the linked issue so `/review-pr` sees the approval in the task.
