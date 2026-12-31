---
status: amends ADR-0086; amended by ADR-0094; superseded by ADR-0101
---

# Small ship work spares Neon when Codex is out

A /ship run of size M or smaller starts on Opus, at the effort ADR 0086 falls back to, when Codex is out of quota or off in T3. Checkers started from Claude Code try Codex first and Antigravity next. ADR 0086 put small work on Neon to use Antigravity quota that Codex left unused. With Codex gone, the checkers need that quota: without it, Claude checks Claude's own work.

The shared launch steps ask once, before the start. Out is Codex's own verdict, read from its app server with no model call. When the quota cannot be read, the work stays on Neon and the launch shows a warning. A thread that already runs on Neon stays there.

We considered asking in the Router. It reads one issue and calls nothing, and the launch steps already decide when a fallback is taken. We also considered moving small work before the quota is out, at some percent used. Codex's protocol tells clients not to judge by percents, and checkers still run on Codex until its quota ends.
