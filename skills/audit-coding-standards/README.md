# audit-coding-standards

Makes your repo's `CODING_STANDARDS.md` when it has none, and checks it when it has one. It shows what it found on a report page, and after your go it files tickets, with the rules in a docs ticket. It changes no file in the repo.

## Use it when

Your repo has no Standard yet, or its rules are spread over `CONTRIBUTING.md`, `CLAUDE.md`, or `.cursor/rules/`. A `REVIEW.md` counts too: its repo rules move into the Standard, and a rule about a whole change goes under Each change. Or it has a `CODING_STANDARDS.md` that may have gone stale after a big upgrade or a few months. Type `/audit-coding-standards` (`$audit-coding-standards` in Codex) to read the whole repo, or add a folder to read less. It only runs when you call it.

In T3 Code, typing it moves the chat to the model of this job's tier, [tier 4](../../core/subagents/model-tiers.md), and starts there with no word from you. The chat stays on that model when the job ends. Add `--here`, as in `/audit-coding-standards --here`, to keep the chat's model.

## What you get

A report page in your browser. Its first line says what "new" means for this run, such as "since the last audit-coding-standards run, 2026-11-01". Then one sentence sums it up: "I found 9 things. I would fix 6. 3 need your choice."

Each row is one of these kinds:

- A rule that is old or wrong, such as "run flake8" when `ruff.toml` replaced flake8, or a rule the stack's own docs now say the opposite of.
- A job with no rule, with the rule it proposes and where that rule came from. Errors with no rule, where most of your code throws `HttpError`, is one. In the Tests area, each of the shared test rules is a topic. A topic your rules lack, and no lint check covers in full, gets the shared rule with its why line, and next to it the tests that break it today, such as a `sleep(500)` in a test. Say no and both go. A repo with no tests gets the rules alone. A sleep, a polling loop, a retry, or a skip with no issue number in a test is found this way, with a lint setting proposed when the linter can catch it. These rules count as yours, so they need no other source.
- Code that breaks a rule, with every place it does. Tests count: a test named against your Tests rule is a place like any other. Before it advises deleting a test, it looks through the last 30 days of failed CI runs. A test that went red there, and green again once someone fixed the code, caught a real bug, so it stays. A test with no such record is judged by the rules alone.
- A job done two ways, with a count for each way, such as dates parsed with `date-fns` in 40 places and `moment` in 12. Your own code that does what an installed package already does counts as a way. The row names the way it would keep and why. After your go the Standard gets a line such as `Dates: date-fns. Old way: moment (#61).`, where #61 is the ticket that moves the old uses. A later run takes the `Old way:` mark off once no code uses that way.
- Old API use: code that calls an API the stack's own docs, read on this run, now call old or deprecated, with what replaces it. With no web access, the page says `Not checked: Old API use, no web access`.
- The folders that break most: the folders that fix and revert commits touch most. The row says the span it counted, such as the last 6 months, picked from how often the repo gets commits. After your go, a folder can get a rule of its own under By folder.

In a repo with no Standard, every area (Names, Structure, Errors, Logging, Tests, and so on) is a job with no rule, so the first run's docs ticket writes the whole file. Rows with new places come first, under Still spreading. A row an open ticket already covers shows as Known and gets no question. A row whose ticket was closed but whose problem is back shows as Came back.

Each proposed rule names where it came from: a page read on this run, what most of your code already does, or you. The model's memory never counts as a source. The size of the repo decides which wins when they differ. In a small repo the docs win. In a bigger one your code's way wins, and the row asks you, with the docs' rule in its reason. The research reads only the stack parts that are due: after a major version bump, after 6 months, or when a part has no row in the Sources table yet. The details are in [research.md](references/research.md).

Then it asks only about the rows that need you, one question at a time, through [grill](../grill/). Rows with a clear answer get no question. A rule from `CONTRIBUTING.md` that says something different from the Standard, such as `.test.ts` against `.spec.ts`, needs you: the row shows both, and you pick. When two or more rows are left, a second model checks your answers for gaps and for facts the code contradicts, and asks you about each one it finds. Then it prints one change list in chat: the tickets, the rules, the lint settings, the scattered rules it moves in, and the Sources table rows. Rows of one type that change the same files share a ticket, such as two rule breaks in the same files, and a row that shares no file with another gets a ticket of its own. Say `go`, or name a line to change, such as `split R7 out of Ticket 1`.

After the go it files the tickets first. Two or more go under one parent epic through [file-epic](../file-epic/), which shows its breakdown for one more go; one goes alone through [file-issue](../file-issue/). Code that breaks a rule gets a ticket that fixes it and turns on the lint setting, unless that rule lost a clash you settled. A job done two ways gets a ticket that moves the old uses. The rest goes in one docs ticket, filed first, which blocks the code tickets so they follow the new rules: the scattered rules moved into the Standard and out of their old files; the delete of a `REVIEW.md` whose rules have all moved, with the lines that point at it, which the change list offers and you can take out; one line in `CLAUDE.md` and `AGENTS.md` that points at the Standard; `.editorconfig`; and the Sources table in `docs/standards/sources.md`. Each rule goes in through the Standard's one shared step, which first looks for a rule that already says it, and sets a tool only when no code breaks it today. Once every ticket exists, the skill puts the ticket numbers into the docs ticket's links. It changes no file in the repo. The one write is a line in the Run table at `~/.agents/artifacts/codebase/runs-<owner>-<repo>.md`, outside the repo, so the next run knows what is new. [ship](../ship/) builds each ticket, the docs ticket too.

The Standard opens with three lines that explain its marks. A rule a tool checks lives in that tool's config, not in the file. `(name)` after a rule names its source. `[eslint, after #61]` means a tool will check the rule once ticket #61 lands. `Old way:` means existing code still uses a way you should not copy. The first area is One way for each job, as in `Dates: date-fns. Old way: moment (#61).` A topic with more than about 40 rules moves to `docs/standards/<topic>.md`. The shape is in [standard.md](../../core/coding-standards/standard.md).

When it finds nothing, the page says so and nothing is filed. When it found nothing wrong but checked some sources again, the page says "I found nothing to fix." and the change list offers a docs ticket with their new dates. Stop the grill before the go and it files nothing. Without GitHub, you still get the report, the talk, and the change list in chat, and the run ends there. A ticket it cannot file, as with a login that may not file issues, stops the run. Say `continue` and it files the rest.

## Needs

- `gh`, signed in, for the tickets, the Known check, open issues that name planned work, and failed CI runs.
- `git`, for the author count and the age of the rules.
- A browser (`open` on macOS, `xdg-open` on Linux), with `python3`, `curl`, and `lsof` for the local server. Without a browser, the `to-artifact` skill (not in this repo) publishes the page instead.
- Web search or the context7 MCP server, for the research.
- An agent that can start subagents, for the research and for the `rule-judge` and `way-judge` helpers in `agents/`, which each read about ten files at a time. They start per `../../core/subagents/facts.md` § Skill agents, on the try list its tier gives for your harness. [link.sh](../../scripts/link.sh) installs both.
- The core: [clean-codebase](../../core/clean-codebase/) scans and builds the page, [health-flow.md](../../core/clean-codebase/health-flow.md) runs the grill, the gap check, the change list, and the filing, [coding-standards](../../core/coding-standards/) holds the Standard's shape, and [facts.md](../../core/subagents/facts.md) says how facts are fetched.
- Its own [checks.md](references/checks.md) and [research.md](references/research.md): where rules live, the four checks, the size of the repo, and how sources are read.
- [grill](../grill/) for the talk, and [file-epic](../file-epic/) and [file-issue](../file-issue/) for the tickets.

## Fits with

- Calls [grill](../grill/), [file-epic](../file-epic/), and [file-issue](../file-issue/).
- [audit-tech-debt](../audit-tech-debt/) runs the same five steps on bad comments, unused code, copies, and hacks.
- [ship](../ship/) can fix a ticket it filed later: `/ship #42`.
