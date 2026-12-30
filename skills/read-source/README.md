# read-source

Answers one question about how a library behaves from the library's own code and tests, at the version your project uses. Your repo stays unchanged.

## Use it when

The docs do not say what a library does in your case, or they say one thing and you see another. Ask in chat, as in "read how hono handles a closed connection", or type `/read-source` with the question. Agents also start it on their own, by the rule in [facts.md](../../core/subagents/facts.md).

To keep a library's source next to your repo because agents read it in most tasks, use [embed-source](../embed-source/). read-source is for a single question.

## What you get

An answer with the version, why it read that version, and the file and line:

```
hono 4.11.1 · the installed version · read in ~/.opensrc/repos/github.com/honojs/hono/v4.11.1
hono runs your onAbort listeners once when the client leaves. It does not stop your callback.
Seen: src/utils/stream.ts:90-95 abort() sets `aborted` and runs each listener, once.
```

It looks in `repos/<lib>` first, when that copy is at your version, then in `node_modules`, and then fetches the source with `opensrc` into `~/.opensrc`. It never deletes old copies there. It runs none of the fetched code.

For a library your project does not use yet, it reads the version your plan names, or else the latest stable one in the library's own registry (npm, PyPI, or crates.io), and says which.

Sometimes it cannot read the source: your version is unknown, `opensrc` is missing, the fetch fails, or the source is private or not in the repo. It then says `Source not read:` with the reason, and answers from the docs and tests. It does not read another version instead.

## Needs

- `opensrc`, from [this fork](https://github.com/linhvu0711/opensrc), to fetch source. The one on npm can return the wrong version, so the skill does not use it. When yours is missing, the skill shows the install command and leaves the install to you.
- `npm`, to look up the version of an npm library you do not use yet.
- `git`, to look for a tag with another name when a fetch fails.
- The explorer, per the core's [facts.md](../../core/subagents/facts.md), for long reading.

## Fits with

- [make-plan](../make-plan/), [triage](../triage/), and [grill](../grill/) start it when a library's docs leave open something their work depends on.
- Reads the copies [embed-source](../embed-source/) keeps in `repos/`.
