---
status: amends ADR-0041
---

# The gate reads a T3 helper's name from its first line

A helper that T3 starts runs as a chat of its own, so its harness does not mark it as a subagent, and the subagent gate did not check it. Now a start through T3 puts `Agent: <name>` as the first line of the task. In a chat that T3's record marks as a subagent, the gate reads that line once and applies the rules in that agent's file, as it does for a helper started by name. A chat with no such line, or one that names no agent in the repo, is not checked. The gate goes back into Antigravity for this, which partly reverses ADR 0041. Devin runs no hooks, so a helper on Devin stays unchecked. We considered relying on the helper's instructions alone, but then nothing blocks a helper that breaks its rules.
