---
status: supersedes ADR-0042; supersedes ADR-0069; supersedes ADR-0082; supersedes ADR-0086; supersedes ADR-0089; supersedes ADR-0094; amends ADR-0013; amends ADR-0040; replaces "Size alone sets a `/ship` thread's effort" in ADR-0043
---

# One tier table picks the model of every subagent and main job

Each subagent and each main job names a tier, 1 to 4, and `core/subagents/model-tiers.md` gives the model and effort each company runs at that tier. A model swap is then one cell, and no job is tied to one harness.

## Subagents

- A subagent's file holds its tier and whether it is a checker. We pick the tier from the hardest step of the job, and the user confirms it for each new subagent.
- The try order lists the companies a subagent tries, by its tier, its checker line, and the main agent's harness. A checker at tier 2 or above tries another company before the main agent's own, since a model rates its own family's work too well. Any other subagent starts on the main agent's own company, except at tier 1 under Antigravity, which has no tier-1 model and uses Claude.
- From Claude Code and Codex the last try is the main agent's own company, so a helper fails only when the main agent fails. Outside T3 that last try is the only one.
- The gate of ADR-0040 sends a helper to the first company in its try order.
- No helper tries Devin, since the owner stopped paying for it. To bring it back, add a `devin` column to the tier models, a `devin` row to the In use table, and `devin` to each try order that should use it. The pull request of ADR-0069 shows the code that `agents.sh` and sync-harnesses need again. build-in-cloud and Devin Review do not read the table and keep Devin.

## Main jobs

- `/grill` and a hard `/ship` ticket are tier 4. `/triage`, `/ready-pr`, `/complete-task`, and every other `/ship` are tier 3. Each runs in the harness you are in.
- `/ship` work of size XS to M goes where the small-ship switch in the tier file says, or runs as any other `/ship` when the switch is `off`. The switch names Gemini Neon in Antigravity, which uses quota that would go to waste.
- Work the switch sends runs at medium effort, or high for a hard ticket. It falls back to your harness's model for the job's tier when Neon cannot run, when its first turn fails at once, or when Codex is out of quota or off in T3. In the last case the checkers need the Antigravity quota. When the Codex quota cannot be read, the work stays on Neon and the launch shows a warning. The user restarts a run that fails later.
- A job typed in a T3 chat on another model changes that chat's model, and the chat stays on it. T3 refuses a change to another harness while a turn runs, so `/ship` work the switch sends elsewhere starts a new thread. `--here` keeps the chat's model.

## Difficulty

Each code ticket has a Difficulty of easy, medium, or hard, kept in the Label store (ADR-0087). The filer rates it from two answers, Unknowns and Stakes, because the filer holds the facts. A helper rates a ticket that has none before its thread starts. Size says how long the work runs, and Difficulty says how hard it is to get right, so Size alone no longer sets the effort. The plan checkers still start by Size, since the rework they save grows with Size.

## The orchestrator

A Neon thread whose first turn fails at once never counted as started. The launch steps archive it (ADR-0090) and start the same work on the fallback. The rest of ADR-0013 holds: the orchestrator retries no thread whose work began.
