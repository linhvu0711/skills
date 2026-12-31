---
status: supersedes ADR-0099; amends ADR-0042; amends ADR-0082; amends ADR-0086; amends ADR-0089; superseded by ADR-0101
---

# A main job names a tier, and runs in the harness you are in

`/grill`, `/triage`, `/ship`, `/ready-pr`, and `/complete-task` each name a tier, and the tier table gives the model and effort for the harness you are in. `/grill` is tier 4. The others are tier 3, and a hard `/ship` ticket is tier 4. The Router used to name Opus for these jobs, because the owner worked in Claude Code. That tied every main job to one harness and kept model names in two places.

Small `/ship` work, size XS to M, is the exception. A switch next to the tier table names the harness and model it runs on, or `off`. It is on Neon in Antigravity, which uses quota that would go to waste. Difficulty still sets the effort there. When Neon cannot run, or Codex is out, small work runs in your harness, not always on Opus.

One of these skills typed in a T3 chat on another model changes the model of that chat, which stays there when the job ends. The new model reads the whole conversation, which `/grill` needs. T3 refuses a change to another harness while a turn runs, so `/ship` work that the switch sends elsewhere still starts a new thread. `--here` keeps the chat's model.

We considered moving the chat back to its old model at the end. That costs a second read of the conversation, and a follow-up on the job would go to the weaker model. We also considered a tier for every skill. A small job such as `/capture` would then leave a design talk on a weaker model.
