<!-- template: shared by /build-in-cloud and /build-and-prove. Render with `render.sh <devin|cursor|local> prompt`. Blocks between `<!-- devin -->` / `<!-- cursor -->` / `<!-- local -->` markers are kept for that executor only; `<!-- cloud -->` keeps a block for devin and cursor and drops it for local. Blocks nest. {{app}}, {{me}}, {{session}}, {{here}}, {{caller}} are per-executor words. -->
# Prompt rules

The prompt file is the only thing the executor gets. It reads no file of ours beyond it. So it carries the issue, the plan, and the rules in
<!-- local -->
full, in this order. `/build-and-prove` writes the file and the session follows the file itself. The head lines (everything above the first `# ` heading) open the file, because the rules block reads `Repo`, `Base branch`, `Branch`, and `Proof folder` by name. A local prompt never has `UI walks`, `Videos`, or `Perf`: the walker does the walks, and `/build-and-prove` measures the `Perf` block.
<!-- /local -->
<!-- devin -->
full, in this order. `devin.sh` sends it as an attachment: Devin's prompt is the head lines (everything above the first `# ` heading) and an `ATTACHMENT:"<url>"` line, and it reads the file whole. So the head lines must stand on their own, and every heading below stays in the file.
<!-- /devin -->
<!-- cursor -->
full, in this order. `cursor.sh` sends the file whole as the prompt text: there is no attachment and no pointer line. The head lines (everything above the first `# ` heading) still open the file, because the rules block reads `Repo`, `Base branch`, and `Size labels` by name.
<!-- /cursor -->

## Skeleton

```markdown
Repo: owner/name
Base branch: main
<!-- cursor -->
Author: Name <email>
<!-- /cursor -->
<!-- local -->
Branch: feat/42-export-orders-csv
Worktree: ~/development/worktrees/acme/shop/feat-42-export-orders-csv
Proof folder: ~/.agents/artifacts/proof/acme-shop-42
<!-- /local -->
<!-- cloud -->
Size labels: XS size/XS · S size/S · M size/M · L size/L · XL size/XL · XXL size/XXL
<!-- /cloud -->
Issue: #42 <title> (<url>) · size M

# Task
<What to build, verbatim from the issue. For a fix: Expected, Actual, Repro.>

# Done when
<the Done-when list, verbatim, numbered to match the Proof rows. A fix's Proof row 1 is its Repro, so the list starts with the Repro as line 1.>

# Facts
<the plan's Facts block>

<!-- cloud -->
# Perf
<the plan's Perf block; drop when the plan has none>
<!-- /cloud -->

# Proved
<the plan's Proved block; drop when no probe ran>

# Proof
<the plan's Proof table>

# Seams
<the plan's Seams block>

# Slices
<the plan's Slices block, in order>

<!-- cloud -->
# UI walks
<the plan's UI walks block; drop when UI is none>

# Videos
<the plan's Videos block; drop when UI is none>
<!-- /cloud -->

# Gates
<the plan's Gates block>

# Decided
<the plan's Decided block, so the executor knows these are closed>

# Out of scope
<the plan's Out of scope block>

# Rules
<the rules block, `render.sh {{me}} rules`, pasted whole>
```

The headings are fixed. The rules block refers to them by name.

<!-- cursor -->
## Author

`Author` is the user's git identity, `git config user.name` and `git config user.email` on the user's machine, as `Name <email>`. The rules block sets it in the workspace before the first commit, so the commits are the user's and not `Cursor Agent`'s.

<!-- /cursor -->
<!-- cloud -->
## Size

`Size labels` lists the six PR size labels in the repo's own spelling, as `{{caller}}` resolved and created them; the rules block picks one with the count script (§ Size in the rules). A repo with no size labels gets `Size labels: none`, and its PR gets no size label. The line starts with `bot ·` when a workflow in the repo labels PRs by size; then the names are the bot's, and the executor leaves the labelling to it. `size M` after the issue line is the issue's size label mapped to its letter, `size none` when the issue has no size label. The executor uses these only to say when the diff lands on another size than the forecast.

<!-- /cloud -->
## Several tickets

A plan with a `Tickets:` line builds several tickets as one PR. `Issue:` is the plan's head issue, an epic or the first ticket, with the plan's `Size` letter. Under it a `Tickets:` line names each ticket as `#<n> <title> (<url>)`, joined by ` · `. `# Task` and `# Done when` hold one `## #<n> <title>` part per ticket, in `Tickets` order, with that ticket's What to build or Done-when list verbatim; the Done-when lines are numbered across every ticket, to match the Proof rows. Every other block appears once, as for one ticket.

## Follow-up

<!-- devin -->
A follow-up goes into a session that already holds the first prompt. Only what changed, same headings, nothing repeated:
<!-- /devin -->
<!-- local -->
A follow-up is the next thing the planning session does itself. Only what changed, same headings, nothing repeated:
<!-- /local -->
<!-- cursor -->
A follow-up goes into an agent that already holds the first prompt. It is a new run on the same agent, same workspace, same branch. Only what changed, same headings, nothing repeated:
<!-- /cursor -->

```markdown
# Changed
<one or two lines: what is different from the first prompt, and why>

# Proof
<only the rows added or changed, numbered to continue the table>

# Slices
<only the slices added or changed>

# UI walks
<only the walks added or changed>

# Videos
<only the videos a changed walk sits in, whole, with their Shows line>

# Check
<which gates to run again: named tests, named walks, named videos>
```

<!-- devin -->
The session keeps the rules it already has. When a follow-up changes a
<!-- /devin -->
<!-- cursor -->
The agent keeps the rules it already has. When a follow-up changes a
<!-- /cursor -->
<!-- local -->
The session keeps the rules it already has. When a follow-up changes a
<!-- /local -->
Decided line, say so under `Changed`.

<!-- cloud -->
## Answer

<!-- devin -->
An answer goes into a session that stopped on a question. It is short: the pick, the fact behind it, and what to do now. No headings the question did not ask for.
<!-- /devin -->
<!-- cursor -->
An answer goes into an agent whose last run ended on a question. It is short: the pick, the fact behind it, and what to do now. No headings the question did not ask for.
<!-- /cursor -->

```markdown
# Answer
<the pick, one line, with the file:line that settles it>

# Why
<one or two lines: what the plan said, what the repo holds, why this pick>

# Changed
<only when the pick moves a Decided line, a Proof row, or a slice; else drop the block>

# Check
<which gates to run again: named tests, named walks, named videos>
```

<!-- devin -->
The session keeps the rules it already has. When the user made the pick
<!-- /devin -->
<!-- cursor -->
The agent keeps the rules it already has. When the user made the pick
<!-- /cursor -->
(a big fork), `Why` says so in one line and still gives the `file:line`.
<!-- /cloud -->
