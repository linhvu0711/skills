# Workarounds for outside tools stay until the tool ships a fix or they break

Five places go around a gap in a tool outside this repo:

- Devin shows an attachment two times when the prompt line and attachment_urls both carry it (devin.sh).
- Cursor's CLI cannot pick a worker ID, so mac.sh writes Cursor's state file.
- nsc gives no machine-readable result for a missing Mac, so mac.sh reads its text.
- T3 gives a Codex chat's shell commands its thread id, but not its hooks (hooks/lib/harness.sh).
- T3's CLI has no project lookup (project.sh).

On 2026-11-28 we checked each one live. All of them still work, and no tool has shipped its fix. They stay until the tool ships its fix or the workaround breaks. Then a fix ticket removes that workaround. Issue #455 tracked them, and we closed it as not planned for this reason. On 2026-12-03 we checked T3 again: it now loads ~/.gemini/GEMINI.md for Antigravity chats, so #548 removes a sixth workaround, the hook that added the shared rules to those chats.
