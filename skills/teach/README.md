# teach

Turns a folder into a private course on one topic, which you come back to over many sessions.

## Use it when

You want to learn a topic over weeks, such as Rust or yoga. Make an empty folder for the topic, open the agent there, and type `/teach` in Claude Code or `$teach` in Codex with what you want to learn. The agent never starts it on its own.

## What you get

The agent first asks why you want to learn the topic, and writes the answer to `MISSION.md`. It then looks for trusted sources and lists them in `RESOURCES.md`. Each lesson is one short HTML page in `lessons/`. It teaches one thing, has you practise it with a quiz or real-world steps, and names one source to read or watch. Cheat sheets go in `reference/`, and the parts every lesson shares, such as the stylesheet, go in `assets/`. Notes in `learning-records/` say what you have shown you know, and the next lesson starts from them.

## Needs

A browser to open the lessons, and web search so the agent can find sources. No other skills.

## Fits with

No other skill in this repo calls it, and it calls none.

## Credits

A copy of `productivity/teach` from [mattpocock/skills](https://github.com/mattpocock/skills), MIT license. The skill text is upstream's, except the `Use when` sentence of the description in `SKILL.md`, which is this repo's own. Upstream's `GLOSSARY-FORMAT.md` is left out, since no step reads it.
