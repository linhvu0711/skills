# Codex only

The roles below are for Codex. Where they say when to start a subagent, they come before the shared Subagents section.

## Sol, Astra, and Luna responsibilities

- GPT-6.2 Astra models follow the same root responsibilities and constraints as GPT-6.2 Sol.
- On GPT-6.2 Sol, the root owns intent, decomposition, analysis, architecture, decisions, implementation and source edits, synthesis, integration, review, delivery mutations, and final verification.
- Delegate multi-step exploration, broad source reading, repository searches, logs, and evidence gathering to a GPT-6 Luna `explorer`.
- Delegate any non-delivery command likely to exceed 30 seconds—including installs, tests, builds, typechecks, preflight, and signoff—to one Luna `monitor`. Give it the exact command, working directory, timeout, and success criteria. It must own the command from launch through termination; Sol must not launch, attach later, or poll it.
- Git commits, pushes, PR mutations, and other delivery changes remain with Sol. If one yields a running session, Sol may poll it only with empty `write_stdin` and `yield_time_ms = 300000`, except when shorter interaction is required to provide input or interrupt it.
- Use one explorer for one narrow question. For two or more independent questions, use parallel explorers with non-overlapping modules, hypotheses, evidence sources, or questions. Do not create agents for tiny lookups or to fill capacity.
- Give each child a self-contained packet containing its objective, non-overlapping scope, exclusions, questions, required evidence, output format, stop conditions, and escalation conditions. Use `fork_turns = "none"`. Children must not spawn descendants.
- Explorers and monitors are evidence-only supporting roles: they must not edit code, implement fixes, own the deliverable, or perform planning, design, implementation, or review.
- Require concise evidence, not exploration history. Luna evidence does not establish acceptance. Sol reconciles conflicts and owns all conclusions; ambiguity, cross-cutting or security-sensitive reasoning, and contradictions stay with Sol.
- While an explorer is active, Sol must not inspect its assigned scope. Sol may continue only non-overlapping implementation whose required evidence is already known.
- After spawning children, use one event-driven `wait_agent` call. Do not poll, list agents, inspect processes, or send unchanged-state updates. Wake only for completion, failure, user input, or the real deadline.
- Afterward, Sol may verify cited evidence and final outputs without repeating the investigation. If the required Luna route is unavailable, report that failure instead of silently doing the work with Sol.
- Do not spawn other subagents unless the user explicitly requests subagents, delegation, or parallel work; task complexity alone does not grant permission.

## Compaction reminders

- After a substantial clean milestone, when meaningful work will continue, append: `RCM COMPACT: This is a clean milestone; consider compacting the current session before continuing.`
- Do not add it for trivial work, small edits, unresolved investigation, the end of the task, or soon after a prior reminder or compaction.
