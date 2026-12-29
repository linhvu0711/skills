# Rate a ticket

How to rate the Difficulty of a ticket to ship that has none, the Router's `"rate": true`, before its thread starts. The rating sets the thread's effort; the rating writer, `rate.sh`, writes it to the Label store and comments the Difficulty lines on the issue.

## Helpers

Start one `explorer` per ticket, per `../subagents/facts.md` § Skill agents, all in one message, in the background (`../subagents/harness.md`, row Start a subagent in the background). Each brief pastes:

- the issue's title, body, and comments;
- the two questions of `../github/issue-rules.md` § Difficulty, with their signs;
- the ask: each sign seen, with its `file:line` or the issue line that shows it. Signs come from the issue text first, and from the code only for a sign the text leaves open. Answer in about two minutes.

## Rule

Answer each question `low` or `high` by § Difficulty's rule, from the signs the helper found, each with a why of a few words. The level follows from the two answers.

A helper that fails, refuses, or is not back after about two minutes: the ticket is not rated, with that reason. Its thread starts on medium.
