# audit-architecture

Finds code that needs a new design: modules too thin, parts that leak their inside, code that is hard to test, and parts built for more than their job. It shows each one as a card with a before and after diagram, and after your go it files the redesigns as tickets. It changes no file in the repo.

## Use it when

Agents in your repo copy the shape they see. Five modules that each pass an order on to the next one tell the next agent to add a sixth. Type `/audit-architecture` (`$audit-architecture` in Codex) to read the whole repo, or add a folder to read less: `/audit-architecture src/notify`. It leaves out vendored, generated, and gitignored files.

In T3 Code, typing it moves the chat to the model of this job's tier, [tier 4](../../core/subagents/model-tiers.md), and starts there with no word from you. The chat stays on that model when the job ends. Add `--here`, as in `/audit-architecture --here`, to keep the chat's model.

## What you get

A report page in your browser. Its first line says what "new" means for this run, such as "since the last audit-architecture run, 2026-11-01". Then one sentence sums it up: "I found 3 things. I would fix 1. 1 needs your choice. 1 is Known: an open ticket covers it."

Each candidate is a card. A card shows the advice (fix, or keep and mark), the change as a title, one reason, a strength badge (`Strong`, `Worth exploring`, or `Speculative`), the kind, and two diagrams side by side: the code as it is, and as it would be. The page builder refuses a diagram that would not draw, and names the card, the side, and the line. It ends with the files involved and how the agent knows, marked Seen or Inferred. There are four kinds:

- Too thin: a module whose interface is nearly as complex as what it does, or one that only passes calls on. A deepening merges them into one deep module.
- Leaks its inside: a caller reads another part's inside, as Checkout reading the Pricing cache.
- Hard to test: no test reaches the part through its interface.
- Heavier than its job: a queue, a layer, or a seam built for one caller.

The parts of the code that changed most in the repo's last 200 commits come first, and cards with new lines sit under Still spreading at the top. A card that needs your choice stands out, and buttons filter the cards by advice. A card an open ticket already covers shows as Known and gets no question.

Then it asks only about the cards that need you, one question at a time, through [grill](../grill/). For a deepening it asks what the new module must hold, which dependencies sit behind its seam, its shape, and which tests stay. When two or more cards are left, a second model checks your answers for gaps and for facts the code contradicts, and asks you about each one it finds. Then it prints one change list in chat: the tickets, the new rules, and the ADRs. Redesigns of one type that change the same files or module share a ticket, such as two thin modules in one folder, and a redesign that shares no file with another gets a ticket of its own. Say `go`, or name a line to change, such as `split R2 out of Ticket 1`.

After the go it files the redesigns as tickets typed `refactor`. Two or more go under one parent epic through [file-epic](../file-epic/), which shows its breakdown for one more go; one goes alone through [file-issue](../file-issue/). [make-plan](../make-plan/) plans each with a lock test only for a behavior the test rules give a test, where no test covers it. A design you keep on purpose gets an ADR, and the next run leaves it out. Those ADRs and each rule for `CODING_STANDARDS.md` go in one docs ticket, filed with the rest, and first when it holds a rule. It adds no comment that links a ticket. It changes no file in the repo. The one write is a line in the Run table at `~/.agents/artifacts/codebase/runs-<owner>-<repo>.md`, outside the repo. [ship](../ship/) builds each ticket, the docs ticket too.

When it finds nothing, the page says so, and the skill asks nothing and files nothing. Stop the grill before the go and it files nothing. Without GitHub, you still get the report, the talk, and the change list in chat, and the run ends there. A ticket it cannot file, as with a login that may not file issues, stops the run. Say `continue` and it files the rest.

## Needs

- `gh`, signed in, for the tickets and the Known check. Without it the run stops at the change list.
- A browser (`open` on macOS, `xdg-open` on Linux), with `python3`, `curl`, and `lsof` for the local server, and the network for Mermaid, which draws the diagrams. Without a browser, the `to-artifact` skill (not in this repo) publishes the page instead.
- `git`, for the change counts.
- An agent that can start subagents: the `design-judge` helper in `agents/`, one per batch of about ten files. [link.sh](../../scripts/link.sh) installs it into Claude Code and Codex.
- The core: [clean-codebase](../../core/clean-codebase/) scans and builds the page, [health-flow.md](../../core/clean-codebase/health-flow.md) runs the grill, the gap check, the change list, and the filing, [codebase-design.md](../../core/design/codebase-design.md) holds the vocabulary and the deletion test, and [facts.md](../../core/subagents/facts.md) says how facts are fetched.
- [grill](../grill/) for the talk, and [file-epic](../file-epic/) and [file-issue](../file-issue/) for the tickets.

## Fits with

- Calls [grill](../grill/), [file-epic](../file-epic/), and [file-issue](../file-issue/). A rule goes in through the Standard's shared step, as in [audit-tech-debt](../audit-tech-debt/).
- [make-plan](../make-plan/) and [ship](../ship/) build a ticket it filed: `/ship #42`.
- Unused code, copies, hacks, and comments go to [audit-tech-debt](../audit-tech-debt/).
- Two ways to do one job go to [audit-coding-standards](../audit-coding-standards/).

## Credits

Adapted from the `improve-codebase-architecture` and `codebase-design` skills in [mattpocock/skills](https://github.com/mattpocock/skills) (MIT). The structure and some sentences come from there, rewritten around this repo's skills. `references/deepening.md` is copied as it is, with only its links to `codebase-design.md` changed. `codebase-design.md` is a trimmed copy, without upstream's drawings, code samples, and Relationships part; it lives in the core, so make-plan reads it too.
