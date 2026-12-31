# write-for-agents

A reference for writing documents that agents read: skills, `AGENTS.md`, `CLAUDE.md`, and the docs they point to.

## Use it when

You're creating or editing a skill, or changing an `AGENTS.md` or `CLAUDE.md`. `/write-for-agents` in Claude Code, `$write-for-agents` in Codex, or the agent loads it on its own when it edits one of those files.

## What you get

No output of its own. It shapes how the agent writes: what goes in the main file and what moves to a linked file, how to word a skill's description so it fires at the right time, how to end every step on a clear done condition, and how to prune lines that change nothing. For skills, `SKILL-MECHANICS.md` adds frontmatter, the choice between a skill the agent can start and one only you can, and the line that opens a skill with relative paths.

## Needs

Nothing beyond Claude Code or Codex. No tools, no other skills.

## Fits with

- [make-plan](../make-plan/) reads it before it writes doc text for an agent.
- The builders of [build-and-prove](../build-and-prove/) and [build-in-cloud](../build-in-cloud/) follow it when they write a skill or an agent file.
- [audit-agent-sessions](../audit-agent-sessions/) follows it for a fix that is a skill, a rule, or steering text.

## Credits

A copy of `productivity/writing-for-agents` from [mattpocock/skills](https://github.com/mattpocock/skills), MIT license. The skill text is upstream's, except the skill's name, the `## Paths` part of `SKILL-MECHANICS.md` and the **Hard limits** paragraph of `SKILL.md`, which are this repo's own.
