# unslop

Edits prose so it stops sounding like an AI wrote it: cuts the stock phrases and puts some voice back.

## Use it when

You have docs, a README, a blog post, or any other non-code text that should read like a person wrote it. `/unslop` in Claude Code, `$unslop` in Codex, or "make this sound human", "de-AI this text", "clean up this writing".

## What you get

The same text, same meaning, without the tells: no "pivotal", "delve", or "testament to", no em dashes, no "It's not just X, it's Y", no forced lists of three, no "I hope this helps!".

> Before: "This powerful tool serves as a testament to modern engineering, seamlessly cutting your build time in half."
>
> After: "The tool cuts your build time in half."

It also adds voice back: opinions, varied rhythm, specific detail.

It also flags jargon and stiff prose: metaphor nouns like "substrate" or "north star", lines about how a thing feels instead of what it does, dense sentences, passive voice, adverbs, fancy words, mannered prose, and notes compressed past reading. Parentheses stay allowed.

A bold lead-in that ends in a period or a colon and is followed by new detail stays; only a bold label that repeats its line becomes prose.

## Needs

Nothing beyond Claude Code or Codex. No tools, no other skills.

## Fits with

- [grill](../grill/) runs it on its ADR and glossary prose before it commits them.
- [make-pr](../make-pr/) runs it on a PR's title and body.
- [make-plan](../make-plan/) reads it before it writes doc text for people, and the builders of [build-and-prove](../build-and-prove/) and [build-in-cloud](../build-in-cloud/) follow it for READMEs and docs.

## Credits

A copy of the `unslop` skill from [poteto/noodle](https://github.com/poteto/noodle) (`.agents/skills/unslop`), MIT license, with rule 16 and rules 26 to 33 copied from the `unslop` skill in [pstack](https://github.com/cursor/plugins/tree/main/pstack) (`pstack/skills/unslop`), also by Lauren Tan, MIT license. pstack's ban on parentheses is left out. Two changes are this repo's: rule 16 adds one sentence that allows a bold lead-in ending in a colon, and the Adding soul part drops its "Use I when it fits" and "Let some mess in" lines, which fight plain writing. The rest of the skill text is upstream's; this repo does not reword it.
