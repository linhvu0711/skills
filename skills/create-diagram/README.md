# create-diagram

Draws a diagram of your code as an interactive HTML page, built only from facts it finds in the code, and opens it in your browser.

## Use it when

You want to see how something fits together: "diagram the checkout flow", "map how auth works", "draw the data model for orders", "what will this look like after the refactor?". `/create-diagram`, or just ask. It picks the type from your question: flowchart, sequence, state machine, class, ERD, data flow, component, deployment, C4, use case, activity, UI component tree, or dependency graph.

## What you get

One page that answers one question. Before the page opens, a check reads its data and names each arrow or step that points at a box that is not there, each box or step with no label, each id used twice or left out, each frame or note step number that is not a step, and a diagram with more boxes than its type allows. You can pan, zoom, and search it, and clicking a box shows the `file:line` it came from. The reply names the question, how to read the picture, and what the code showed that you should know, for example:

```
Type: sequence · Question: What happens when a shopper checks out? · Scope: shop-api · Mode: current
Findings: inventory-svc is called twice per order, once by cart and once by payment.
```

Ask about a planned change and the page gets a switch between the current code, the planned code, and a diff of the two. The page lives under `~/.agents/artifacts/diagram/`, outside your repo. A diagram made before the folder moved stays under `~/.codex/artifacts/diagram/`.

## Needs

- A browser, and `open` (macOS) or `xdg-open` (Linux).
- `python3`, for the data check and to serve the page on `127.0.0.1`, through the shared steps in [open.md](../../core/page/open.md).
- Optional: a hidden browser the agent can drive, playwright-cli run by `npx @playwright/cli` or your harness's own, per `../../core/subagents/harness.md`, so the agent can check the page itself. Ask to watch and it opens a window. Also the `impeccable` skill to match your design system.
- On a machine with no browser, the `to-artifact` skill, which publishes the page instead.

## Fits with

- Nothing calls this skill; you run it.

## Credits

Thanks to [humanlayer/skills](https://github.com/humanlayer/skills) for the `show-me` skill, which gave us the idea (MIT license). No text was copied.
