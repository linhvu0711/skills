---
name: create-diagram
description: "Draw a code or architecture diagram as an interactive HTML page, built from facts found in the code, and open it in the browser for review. Use when the user asks to diagram, draw, map, or visualize how a feature, module, system, app, data model, request, or deployment works or fits together, or asks how the code will look after a planned change. Covers flowchart, sequence, state machine, class, ERD, data flow, component, deployment, C4, use case, activity, UI component tree, and dependency graph."
---

Paths in this skill are relative to its real folder: the one that holds this `SKILL.md`, after links are followed, as `realpath` prints it. Before you run or read one of them, put that real folder's absolute path in front of it.

One page answers one question. The page is `assets/shell.html`: it draws nodes, edges, and groups from a `DATA` object and gives the reader pan, zoom, search, a detail panel with file paths, and a current/planned switch. Your work is to choose the type, gather facts from the code, and lay them out.

## 1. Frame

Write one line before anything else:

`Type: <type> · Question: <one sentence> · Scope: <feature, module, or system> · Mode: current | planned`

- The type comes from the table in `references/catalog.md`. Two types when the question has a structure half and a behavior half; never more.
- Mode is planned when the chat holds a plan or proposal, or the ask says "if we", "after", "with the new". Otherwise current.

Done when the line is written and `references/types/<type>.md` is loaded.

## 2. Gather

Collect facts with read-only explorer agents when the repository's instructions require or allow delegation; otherwise gather them yourself. Give each agent one narrow question, the type card's "Facts to collect" list, the scope, and this return shape: one line per node (`id · label · kind · path:line · note`) and one per edge (`from → to · verb · path:line`). Every fact points at a file; a fact with no file stays out.

Planned mode: read the plan and mark what it adds, removes, or changes, by the rules in `references/change-mode.md`.

Done when every node has a path, every edge has a verb, and the list fits the type card's node budget. Over budget: cut in the catalog's order (single-edge nodes, then collapse a cluster, then split into two pages).

## 3. Lay out

Give each node grid coordinates by the type card's layout rule. Flows read left to right; hierarchies and stacks read top to bottom. Siblings share a row or a column. An empty cell separates clusters.

Done when no two nodes share a cell and every edge crosses at most one other edge. Move nodes until that holds.

## 4. Build

1. Create `$HOME/.agents/artifacts/diagram/` when needed, and copy `assets/shell.html` there as `diagram-<slug>.html`. Generated files stay outside the repository unless the user asks for a repository path.
2. Replace `const DATA = {};` with the object. Schema and a worked example: `references/page.md`.
3. Fill `title` (a product name), `question`, `scope` (repo · branch · commit · date), 2 to 4 `guide` lines, and `findings`: what the code showed that the user should know, such as cycles, dead paths, writes that bypass the machine, plan gaps.
4. Check the page: `python3 scripts/check_data.py <page>`. Each problem line on stderr names a node, edge, group, participant, step, frame, or note to fix in `DATA`; fix it and run again until it prints `ok:`.
5. When the project has a design system (tokens, a theme file, `AGENTS.md` or `CLAUDE.md`), move the shell's `:root` tokens onto it; otherwise the shell stays as it is. Reach for `impeccable` only to adapt the visual design, and only when it is installed.
6. Serve the page: step 1 of `../../core/page/open.md`, with the artifact folder and `diagram-<slug>.html`. Check that URL in a hidden browser, one the user does not see, per `../../core/subagents/harness.md`, row Check a page in a hidden browser, with session `diagram-<slug>`, from the artifact folder. `snapshot` and `screenshot --filename <path>` show the page. Look once, and fix what the rendered page shows. playwright-cli's `open` fails, or no browser tool: check the `DATA` object against the node list by reading.

Done when the page shows every node in the fact list, with its path in the panel.

## 5. Deliver and reply

Follow `../../core/page/open.md` whole: it serves the page and opens it in the user's own browser, or publishes it on a headless host. Do it again after every change to the page. Reply with the link it gives, the HTML file path, the frame line, the guide lines, and the findings; the page carries the rest.
