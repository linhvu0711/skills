---
status: supersedes ADR-0097; amends ADR-0042; superseded by ADR-0101
---

# Helpers stop trying Devin

Tier-2 helpers no longer try SWE-2.1 in Devin first. The owner stopped paying for Devin, so that try could only fail and move on. The tier tables have no Devin column and no Devin row in the In use table, and sync-harnesses no longer calls Devin. Each tier-2 helper now starts on the main agent's own company: Claude Sonnet from Claude Code, GPT Terra from Codex, and Gemini Neon from Antigravity. build-in-cloud and Devin Review in ready-pr do not read the tables, so they keep Devin.

To bring Devin back with a new model, add a `devin` column to the tier models table with a model at each tier that fits, a `devin` row to the In use table, and `devin` first in each try order that should use it. agents.sh then needs Devin's effort list and model form back, and sync-harnesses its live call to Devin. The PR of this ADR removed both, so its diff shows what to restore.

We considered keeping the column with `none` in each cell and Devin marked not in use. That is a smaller change, but it leaves a column nobody fills and a Devin check with nothing to check.
