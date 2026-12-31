---
status: amends ADR-0082; amends ADR-0013; amended by ADR-0089; amended by ADR-0090; amended by ADR-0094; superseded by ADR-0101
---

# Small ship work runs on Neon

A /ship run of size M or smaller runs on Gemini Neon in Antigravity, at medium effort, or high for a hard ticket. L and up stays on Opus. The owner works in Claude Code every day, and checkers started from Claude Code now try Codex first, so Antigravity quota would otherwise go unused.

In T3, a /ship typed in a thread on another model starts a new thread on the Router's model and ends with its link. An issue holds everything the plan reads, and work with no issue passes its brief in the new thread's first message. When Neon cannot run, because the mode is not full-access or the first turn fails at once as it does when the quota is out, the run falls back to Opus at the effort ADR 0082 gives. The user restarts a run that fails later.

This also amends ADR 0013. A Neon thread whose first turn fails within about a minute never counted as started, so the orchestrator settles it and starts the same work on Opus. The rest of ADR 0013 holds: the orchestrator answers no question, and retries no thread whose work began.

We considered switching the thread in place, so the new model reads the whole chat. T3 refuses a switch to another provider while the thread's turn runs, and a helper thread that makes the switch from outside adds a thread to every run anyway. We also considered a trial run before the change, but it would show nothing the first real ticket does not.
