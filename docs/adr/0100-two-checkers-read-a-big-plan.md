---
status: supersedes ADR-0020; supersedes ADR-0021; supersedes ADR-0023; supersedes ADR-0031; supersedes ADR-0083
---

# Two checkers read a big plan, with fresh eyes

The main chat writes every plan. On a plan of size L or more, 100 changed lines, make-plan can start two checkers side by side before the user sees the plan. `plan-correctness-checker` looks for what would make the build fail or ship the wrong thing. `plan-design-checker` looks for a code shape the plan should not build. One checker with both lists let the bug hunt crowd out the design read.

Each checker starts on its own signs. Correctness starts when the chat can name what a wrong plan would break and that fix costs real work. Design starts when the plan adds a new shape, moves logic, or touches a part with signs of a wrong design. When unsure, the chat skips that checker. The summary gives the reason for each skip. Plans below L skip both, since a second read of a small plan costs more than it finds.

A checker gets the issue, the plan, a clean copy of the code, and the rules it checks against. It never gets the planner's notes or the chat, so it does not take a planner's mistake as a fact. ADR-0101 picks its model.

The plan is also the only place a second model checks design. We traced 19 design faults to their pull requests, and in none did the code differ from its plan. So ready-pr adds no design read of the built code, and a design fault that review-pr finds stays a nit.
