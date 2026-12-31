---
status: amends ADR-0082; superseded by ADR-0094
---

# Opus ship threads stop at high

A `/ship` thread on Opus runs at medium effort, or high for a hard ticket. ADR 0082 gave medium, high, and xhigh for easy, medium, and hard. The owner picked the lower efforts. They match the ones ADR 0086 gives Neon, so a thread that falls back to Opus keeps its effort. Easy and medium tickets now run the same; Difficulty keeps its three levels.
