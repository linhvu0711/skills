# Audit skills are split by the fix a find needs

Each audit skill owns the finds that one kind of fix settles: audit-tech-debt finds code that must go, audit-coding-standards finds code that must be written one way, audit-architecture finds code that needs a new design, audit-agent-speed finds what makes agents wait or uses up the machine, and audit-speed-and-cost finds what makes an app's users wait or costs its owner money. A skill handles each find it makes, and an open ticket marks the find as known for the others. We turned down these shapes:

- **One skill for every kind.** One scan and one report found less of each kind.
- **A list of finds that belong to another skill.** The user would have to start a second skill to act on a find already in front of them.
- **Twisted logic, or a package used for one small thing, as kinds of clean-up.** Both gave rows the user turned down.
- **A tests audit, or a tests check in audit-tech-debt.** The test rules live in the Standard, so audit-coding-standards finds old bad tests. Two checkers on one rule can disagree.
- **audit-agent-files as a mode of audit-agent-sessions, or one skill with a cached verdict per file.** The two share only the report and the filing, so a mode would branch every step. In 30 days, 703 of 1,234 commits touched scripts, hooks, or core, and any of them can make a cached verdict wrong.
- **audit-agent-speed as a mode of audit-agent-sessions, or as two skills, one for waiting and one for compute.** audit-agent-sessions starts one reader per session, and one machine held 1,023 session logs for 30 days, so times come from a script over all of them. Waiting and compute come from the same logs and often share a cause, such as a heavy test suite, so two skills would report it twice.
- **Two skills, one for speed and one for cost.** Most of these problems do both, as a query that runs too often does, and the fix is nearly always to do less work. Both skills would read the same provider numbers and report the same problem twice.
