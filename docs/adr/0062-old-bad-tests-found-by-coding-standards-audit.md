# Old bad tests are found by audit-coding-standards

The test rules live in each project's `CODING_STANDARDS.md`, and `audit-coding-standards` already checks every file against that file, test files too. So it is the one skill that finds old tests that break a test rule. Where a tool can catch the break, it proposes a lint check. We turned down a tests check in `audit-tech-debt` and a new tests audit. Each would put a second checker on the same rules, and two checkers can disagree.
