# create-prototype

Builds a clickable HTML prototype of a UI change, inside your app's real shell and at final look, so you can review it before anyone writes the real code.

## Use it when

You've agreed on a UI change and want to see and click it first. It only runs when you call it: `/create-prototype billing page`.

If all you have is an intent ("a better billing page"), it stops and lists what it still needs to know. Settle that with [grill](../grill/) first.

## What you get

- One self-contained HTML page, opened in your browser at a local URL. Every control in scope works: dropdowns, tabs, dialogs, form errors, toasts.
- A floating state panel that flips each part through its states (loading, empty, error, disabled...). The backtick key hides it.
- `scope.md`, the checklist of what the prototype covers, and `tokens.md`, the colors, fonts, and spacing it copied from your app, plus the real app screens it used as references.

Everything lives under `~/.agents/artifacts/prototype/<slug>/`, outside your repo. Ask for a change and the same file updates. A prototype made before the folder moved stays under `~/.codex/artifacts/prototype/`.

## Needs

- `python3`, to serve the page on `127.0.0.1`, through the shared steps in [open.md](../../core/page/open.md).
- A browser, and `open` (macOS) or `xdg-open` (Linux).
- Optional: a hidden browser the agent can drive, playwright-cli run by `npx @playwright/cli` or your harness's own, per `../../core/subagents/harness.md`, so the agent can click through the prototype itself. Ask to watch and it opens a window. Also a clipboard tool, through [copy.sh](../../core/copy.sh), to copy the URL; the `impeccable` skill for the visual design; a tool with screens and flows from real apps, such as the Mobbin MCP, for references.
- On a machine with no browser, the `to-artifact` skill, which publishes the page instead.

## Fits with

- [grill](../grill/) settles the scope when the conversation holds only an intent.
