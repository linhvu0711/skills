---
status: replaces "Size alone sets a `/ship` thread's effort" in ADR-0043; amended by ADR-0086; amended by ADR-0087; amended by ADR-0099; amended by ADR-0094; superseded by ADR-0101
---

# Difficulty sets a ship thread's effort, and the filer rates it

Each code ticket has a Difficulty of easy, medium, or hard, kept as a `difficulty/` label. The Router gives the ticket's `/ship` thread Opus medium, high, or xhigh from it. The filer rates it when it writes the ticket, from two answers of low or high, Unknowns and Stakes. A helper rates a ticket that has no label before its thread starts.

Size alone used to set the effort, and we had turned down a second label. Size says how long the work runs. It does not say how hard the work is to get right: a big file move needs little thought, and a small change to a file format that many parts read needs a lot. We considered having the orchestrator rate each ticket at every start, but the filer holds the facts, and a rating on the issue is one the user can see and change. We considered writing the effort on the issue, but every open issue would go stale when the models change. We considered Difficulty as the gate for make-plan's checkers too. A plan check saves rework, and rework grows with Size, so that gate stays on Size.
