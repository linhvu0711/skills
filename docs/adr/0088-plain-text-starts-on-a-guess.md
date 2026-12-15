---
status: amends ADR-0046
---

# Plain text starts on a guess

run-in-t3 also takes a problem or an idea in plain text, with no issue. When the user names no skill, the agent picks `/triage`, `/ship`, or `/grill`, starts the thread at once, and reports the skill as its guess. It asks only when it cannot choose between two skills, or when the text is too vague to act on. An unlabeled issue still gets a Proposal and waits for a yes, per ADR 0046.

The user typed the text a moment ago and reads the report, so they can stop a wrong guess early. We considered the same wait as for an issue. That keeps one rule for both, and a wrong `/ship` never starts to build, but it costs the user one reply on every start.
