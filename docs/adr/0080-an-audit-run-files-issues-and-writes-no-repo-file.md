---
status: supersedes ADR-0033; amends ADR-0058
---

# An audit run files issues and writes no repo file

After the user's go, an audit run only files issues. It changes no file in the repo it reads. Each change it settles, whether an ADR, a comment edit, a rule, a lint setting, or a line in a config or agent file, goes into a ticket: under `## Docs to write` on the code ticket whose files it changes, or else on a docs ticket filed beside the code tickets. A docs ticket that holds a rule of the Standard comes first and blocks the code tickets, so they are planned against the new rules. A docs ticket links other tickets by find, and the flow fills in their numbers after filing. The Run table line stays: it lives outside the repo.

Before, the run wrote these files into the checkout and left them uncommitted. On 2026-12-09 two runs in proofbox left 26 files that way on `main`: one run's edits never reached a PR, and the other's copies stayed behind after their own PR merged.
