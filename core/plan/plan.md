# Plan rules

The plan is what the executor follows; `../../skills/make-plan/references/executor.md` says what it has, what it lacks, and how it works a plan. Every decision that needs judgment is made here.

Contents: § Vocabulary, § Shape, § Chat plan, § Several tickets, § Filling the blocks, § Plan check, § Done. Four parts sit in their own files, next to this one. Read each when its case comes up:

- `slices.md`: how each line is proved, which tests are new, and how the work is cut. Every plan needs it.
- `screens.md`: the look, walks, before shots, and videos. Only for a plan with a Done-when line on a screen.
- `type-variants.md`: what a `fix`, a `refactor`, or a `perf` adds.
- `ready-to-build.md`: the short path, for an issue with `ready-to-build`.

## Vocabulary

- **Seam**: where a module's interface lives, per `../design/codebase-design.md`. A plan's seams are external ones: the public place a caller and a test both cross, a function, a route, a command, a screen. Tests live at seams, never inside.
- **Slice**: one change and its proof: the new tests `slices.md` § New tests gives it, or, with none, what its `Check:` line names. One seam, one change, one commit. Each test has one `Then`. A test that needs no change of its own rides in the slice whose change covers it.
- **One-time check**: a command run on the finished change, not kept as a test, whose result goes in the PR. It exits 0 only when the line holds (`slices.md` § Proof). For a line on a screen, its UI walk is one.
- **Probe**: a small run, outside the repo's tree, that settles a fact reading cannot, per `../../skills/make-plan/references/probes.md`. Its answer is a `Proved` line.
- **Stale doc**: a doc that says what the code did before the change: a README section, a guide, a `CHANGELOG`, an ADR, `--help` text, an `.env.example`. A doc the change needs and nobody wrote is stale too.
- **Tracer bullet**: the first slice, after a delete slice when there is one, runs the thinnest path end to end, so every later slice widens a path that already works.
- **On a screen**: a Done-when line a person checks by looking at the running app: text, layout, color, wrap, width, order, a dialog. A web page, a desktop window, and a command's printed output in a terminal all count, so a CLI that prints lines is `UI: terminal`. A line only a program reads (a return value, `--json`, an API or MCP field, a file) is off a screen.
- **Proof**: the artifact that shows a Done-when line holds: a new test, an existing one, or a one-time check, or the reason none of them can see the line; for a line on a screen, also a UI walk's screenshot plus the video that shows it.
- **UI walk**: a scripted pass through the running app, by hand in the executor's desktop: web in a browser, a desktop app, or a terminal.
- **Before shot**: a screenshot of a walk's screen on the base, taken before any change, so a reader of the PR sees what changed. Only a walk whose screen exists on the base, and looks or acts different after the change, has one.
- **Video**: one recording of one or more walks, in order, from one `Setup`. Every walk is in exactly one video.
- **Review block**: the plan in the words a person needs to approve it: what changes, how, what it touches, the choices, the risks, how we know it works, the new tests, and the scope. The page shows it as the Review view, its first tab. Everything under it is for the executor.
- **Change map**: the one diagram in the Review view. A box is a part with a job, named in the repo's own words (`CONTEXT.md` first); an arrow is what moves between parts, or who asks whom; a group is the app or package the parts live in. A store box names the tables, columns, or keys that change. Files are a box's details, never boxes, and an import is never an arrow.
- **File changes**: every file the plan adds, edits, deletes, or moves, with the slices that change it. The Review view draws it as a file tree under the Change map.

## Shape

Write every block in this order. Drop a block only when no probe ran (`Proved`), no Done-when line is on a screen (`UI walks`, `Videos`), nothing was decided (`Decided`), or the issue is not a `perf` (`Perf`). `Plan check` is never written in steps 4 to 8: only `../../skills/make-plan/SKILL.md` step 9 adds it, after a check ran (§ Plan check).

```markdown
# Plan: #<n> <issue title>
Size: size/<x>    Type: <type>    Date: YYYY-MM-DD

## Review
Change:   <before> → <after>, a few lines
Approach: <how it is built, and why not the other way>, a few lines
Blast radius:
  Touches:    <the modules or packages the change reaches, comma list>
  Dependency: none | <name>, D<n>
  Schema:     none | <table, column, migration>
  API:        none | <route, command, tool, or export a caller uses>
  Config:     none | <env var, config key, flag>
  CI:         none | <workflow, job>
Choices:
  - Fork: <question> → <pick> (user)
  - D<n>: <the decision>. Risk: <what a wrong pick costs>
  - D<n>: <the decision>. Risk: <what a wrong pick costs> (hard to undo)
Risks:
  - <what we believe>. If wrong: <what breaks>. Proved: P<n> | not proved
Works when:
  - #1 <Done-when line 1 in plain words>
  - #2 <...>
New tests:
  - `<test file>` "<case>": <how the break happens and the harm when it breaks unseen>
In:  <what the plan builds>, a few lines
Out: <what it leaves, with O refs>, a few lines

## Change map
| Ref | Part | Job | Change | Group | Kind | At | Grid |
|---|---|---|---|---|---|---|---|
| M1 | setup command | now only asks Lifecycle | changed | CLI | part | `apps/cli/src/setup.ts` | 0,1 |
| M2 | Lifecycle | install order, restore on fail | new | Collector | part | S1 | 1,1 |
| M3 | Store | settings: + grant.<browser> keys | same | | store | `core/src/store.ts` | 3,1 |
| M4 | plutil | macOS tool | new | | outside | | 2,0 |
Flows:
- M1 → M2: install (new)
- M1 → M3: writes agent (removed)

## File changes
| File | Change | Slices | Note |
|---|---|---|---|
| `src/orders/export.ts` | edited | S1, S2 | streams CSV beside JSON |
| `src/orders/csv.ts` | new | S1 | writes one order as a CSV row |
| `src/orders/format.ts` → `src/orders/formats/json.ts` | moved | S2 | |
| `src/orders/__snapshots__/export.test.ts.snap` | edited, generated | S2 | |

## Facts
Repo: owner/name        Base: main
Test: <cmd>             Typecheck: <cmd>      Lint: <cmd>       Build: <cmd>
Run: <cmd>              UI: web | desktop | terminal | none
Open: <how the executor reaches the UI after Run>
Screen: <web on linux: 1432x795 and 390x664 | web on macos: 1200x580 and 390x580 | desktop: window size | terminal: cols x rows>
Platform: linux | windows | macos-outpost
Standards: <the Standard first when the repo has one, then the other files that hold rules, or "the code">

## Perf
Metric:    <what is measured, and its unit>
Command:   <one command that prints the metric>
Before:    <the issue's Baseline line, word for word>
Pass rule: <median of n runs per side, in turns on base and head; head reaches the Target; the gap is larger than the spread>

## Proved
- P1 <the fact, with the value, shape, or limit the build needs>: <what ran,
  one clause>, <YYYY-MM-DD>. Used by <S2, D1>.

## Summary
<a few lines: what changes, the path slice 1 takes, the counts>

## Proof
| # | Done-when line | Test (file, case) | UI walk | Video | Artifact |
|---|---|---|---|---|---|
| 1 | <line verbatim> | `orders.test.ts` "exports csv" | walk 1 | video 1 @ step 4 | screenshot 1 |
| 2 | <line verbatim> | `api.test.ts` "returns 400 on bad range" | none | none | test |

## Seams
- <name>: `file:line`, <why the interface lives here>

## Slices
Slice 1, proves #1 and #2: <seam name>
  Reuses: `file:line`, <what it does for this slice> | none, D<n>
  Change: `file:line`, <what>. Copy the shape of `file:line`.
  Docs:   `README.md:88`, <what the doc says after this slice>.
  Check:  <a slice with no new test only: the existing test, `file` "case", or the one-time check, and what it shows>
  Test `orders.test.ts` "exports csv"
    Given:  <fixtures, data, login state, exact values>
    When:   <the one call through the seam>
    Then:   <a literal result, never computed>
    Red:    <a fix's first test only: what it shows on the base, `type-variants.md` § fix>
    Mutate: <a test green before its own change only: `file:line`, the one edit that turns it red, `slices.md` § Tests that can fail>
  Test `orders.test.ts` "exports nothing for an empty store"
    Given:  <...>
    When:   <...>
    Then:   <...>

## UI walks
Walk 1, proves #1
  Setup:    <seed or fixture commands in backticks, then `walk-browser <url> --viewport-size=w,h` when the walk opens its own page, or none>
  Where:    <route, window, or screen name>
  Steps:    <click "Export CSV", type ..., press Enter; exact labels>
  See:      <exact text or element>
  Must not: <console errors, failed requests, error text in the log>
  Before:   <none | as walk n | the steps on the base that reach the same screen; what it shows there now>

## Videos
Video 1, Setup of walk 1, shows walks 1, 3
  1. <step with exact label>
  2. ...
  Shows: #1 at step 4, #3 at step 7

## Gates
Slice done: its new tests or its `Check:` green, typecheck green. A `Check:` that
            names a UI walk stays open until the walks.
Task done:  every Proof row has its artifact, every `Check:` green, full suite green, lint green,
            build green, and these existing tests untouched and green:
            <names>.

## Decided
- <choice>: <what was picked, one clause why, file:line>
- new `<name>`: nearest is `file:line`, <the line that keeps it from serving>; hides <what it hides behind its interface>

## Out of scope
- <from the issue's Scope Out, plus anything the plan chose to leave>

## Plan check
By: plan-correctness-checker · <n> round(s); plan-design-checker · <n> round(s)
- Correctness F1 <what was wrong>. Proof: <file:line, or command and result>. Done: fixed (<ref>) | asked you (<answer>) | kept (<why>)
- Design F1 <what was wrong>. Proof: <file:line, or command and result>. Done: fixed (<ref>) | asked you (<answer>) | kept (<why>)
```

## Chat plan

A chat plan (`../../skills/make-plan/SKILL.md` § Forms) has no issue. It takes the shape of one ticket, with two changes. The head line has no number: `# Plan: <brief title>`. And a `## Brief` block comes after Out of scope, last but for a `## Plan check` block: the brief's `Task` and `Done when` lines from `../../skills/make-plan/SKILL.md` step 2, word for word, since there is no issue for the build prompt to quote.

```markdown
## Brief
Task: <one to three lines>
Done when:
- <Done-when line 1>
- <...>
```

## Several tickets

Several tickets of an epic, a set of plain tickets, or a whole epic make one plan in the shape above, built as one PR. Four changes:

- The head line names the epic for a whole epic, else the first ticket: `# Plan: #<n> <its title>`. Under `Size`, a `Tickets:` line lists every ticket the plan builds, in build order, as `Tickets: #71 #73 #74`. The PR closes the head line's issue and each ticket.
- `Size` is the size of the whole plan on the line scale of `../sizing/size.md`, up to `size/XXL`.
- Proof rows go ticket by ticket, in `Tickets` order, numbered from 1 across the plan; each Done-when cell starts with its ticket, as `#73: <line verbatim>`.
- Each ticket's rules of `type-variants.md` hold for its own Proof rows and slices: a fix's Repro is the first row of its ticket, and the first slice of its ticket proves it.

## Filling the blocks

The repo rules come before every rule in this file, per `../coding-standards/repo-rules.md`. Active ADRs are not repo rules: they are defaults the plan follows, and work that goes against one is a fork, per `../adr/adrs.md` § Planning. The test rules, `../coding-standards/test-rules.md`, decide which tests a slice lists and how each one is written: read the file whole before the first slice, and cite a rule by number and name, as test rule 4, Bug first. A repo rule on the same topic wins over a test rule. Where a repo rule and a rule here differ, such as which code or which cases get a test, the plan follows the repo rule.

Write plain marks: no long dash and no curly quote outside backticks. `../../skills/make-plan/scripts/build_page.py` refuses each one and names its line.

`../../skills/make-plan/scripts/build_page.py` refuses a part over its limit:

| Part | Limit |
|---|---|
| Review `Change`, `Approach`, `In`, `Out` | 4 lines each |
| Review `Choices` | 3 `D<n>` lines, the ones marked `(hard to undo)` not counted |
| Review `Risks` | 3 lines |
| Summary | 3 lines |
| Change map | 2 maps, 12 parts each |
| Map `Part` | 20 characters |
| Map `Job` | 30 characters |
| Map flow label | 20 characters |

### Summary

A few lines: what changes, the path slice 1 takes, and the counts. The page shows it as the Overview lead.

### Review

Written last, from the blocks under it, and placed first. It is for a person who approves the plan and never reads a slice, so it uses the issue's words and the repo's names, and no plan words (`slice 2`, `walk 1`); refs (`D2`, `P1`, `#3`, `O1`) are fine, since the page links them. Each part keeps its limit; a part that needs more says less.
- `Change` says what a user or a caller sees before and after, not which files move.
- `Approach` names the way the plan builds it and the way it does not, with the reason in one clause.
- `Blast radius` has all six lines. `none` is a finding: it tells the reader the plan checked. `Dependency` names every package the plan adds or bumps, with its `Decided` ref.
- `Choices` lists every big fork, marked `(user)`, then every `Decided` line marked `(hard to undo)`, its `Choices` line ending `(hard to undo)` too, so `/ship` sees it; then the other `Decided` lines whose wrong pick costs the most, up to the limit. Nothing was forked or decided: one line, `- none`.
- `Risks` holds the beliefs the plan rests on with the worst failure, each with what breaks if it is wrong and the `P` line that proves it, or `not proved`. No belief carries a risk: `- none`.
- `Works when` has one line per Proof row, in order, the Done-when line in plain words.
- `New tests` has one line per new test in the slices: its file and its case as the slice has them, then how the break happens next to the harm when it breaks unseen, as in `` `orders.test.ts` "charges once": a double click on Pay charges the buyer twice ``. No new test: one line, `- none`. `../../skills/make-plan/scripts/build_page.py` refuses a plan whose list and slices do not match.
- `In` and `Out` are the scope. `Out` names the `Out of scope` lines by their `O` ref.

### Change map

Drawn when a part is added or removed, a job moves from one part to another, or a flow is added, removed, or changes. A change inside one part's job draws no map: the block holds one line, `None: no part or flow changes.`, so the reader sees that the plan checked.
- A part is named in the repo's words and carries its job, or how its job changes, short enough to fit the box; the builder names a `Part`, `Job`, or flow label over its limit. `Change` is `new`, `changed` (the job changes), `removed`, or `same`. A `same` part is on the map only when a changed flow touches it.
- `Kind` is `part`, `store` (a table, a file, a cache: its `Job` names what changes in it), or `outside` (a tool, a service, a person, or an app the repo does not hold).
- `At` is the files of a part that exists now, `file` or `file:line`, comma list, or the slice that makes a new one (`S2`). An `outside` part leaves it empty.
- A flow names what moves or what is asked, never `imports`, in a few words. `(same)` may be left out.
- Over the part limit: merge the `same` parts no changed flow needs, then parts of one group whose flows match. Still over: one map per area, each block headed `## Change map · <area>`.
- `Grid` is `column,row`, both 0 or more, and no two parts share a cell. Flow goes left to right: people and outside callers on the left, stores on the right. The parts of one group sit in cells next to each other, with no other part inside the group's area.

### File changes

Every file the slices add, edit, delete, or move, one row each, written after the slices and before the Review.
- `File` is the path from the repo root in backticks; a moved file is `` `old` → `new` ``.
- `Change` is `new`, `edited`, `deleted`, or `moved`. A file a tool writes whole, such as a migration, a snapshot, or a lockfile, adds `, generated`, and a name the tool picks is written with a `<name>` part, as `` `migrations/0006_<name>.sql` ``.
- `Slices` names each slice that changes the file, `S1, S3`.
- `Note` says the file's job or what changes in it, in a few words, and may be empty.

The page draws it as a file tree under Blast radius. `../../skills/make-plan/scripts/build_page.py` refuses a plan with no block, a row with an unknown change, a moved row with no `→`, a row with no slice or a slice the plan lacks, a row whose slice does not name it (a generated row is not checked), and a file listed twice.

### Facts

Every command is read from CI config, package scripts, or the README, never guessed. `Open` says how the executor reaches the UI from a fresh machine: a URL after `Run`, a window that appears, a command to type in a terminal of the size `Screen` names. `Platform` and `Screen` fit the executor as `../../skills/make-plan/references/executor.md` describes it: `Screen` is the size that file gives for the executor and the platform, and a wider layout needs a scroll or zoom step in the walk. A web walk on the linux Sandbox opens its page with the browser starter, `walk-browser <url> --viewport-size=1432,795`, at laptop size, and `--viewport-size=390,664` at phone size, the page of an iPhone 13 or 14. The browser draws 4 px on each side of the page and 85 px of bars, and the taskbar takes 20 px of the 1440x900 screen, so a wider page runs off the right and a taller one under the taskbar, and the video hides that part. A web walk on the macos Sandbox, 1280x800, uses `--viewport-size=1200,580` at laptop size and `--viewport-size=390,580` at phone size: the window opens 53 px from the top, the browser bars take 80 px, and the Dock ends the free area at 726 to 729 px, and macOS shrinks a taller window, which cuts the page. `../../skills/make-plan/scripts/build_page.py` refuses a `--viewport-size` over 1432x795 on linux, and over 1200x580 for `Platform: macos-outpost`.

### Proved

One line per probe, numbered `P1`, `P2`. The fact first, as exact as a `Then`: the value, the shape, the limit, the error. Then what ran, in one clause, and the day. `Used by` names each slice, walk, or `Decided` line that rests on it; a probe nothing uses was not needed, and its line goes. A big fork's option that a probe backs names its `P` line.

### Gates

Name the existing tests that cover the touched seams, so the executor keeps them green rather than editing them. `../../skills/make-plan/scripts/build_page.py` refuses a plan with no `Slice done:` or `Task done:` line.

### Decided

Every small fork, one line each, so the user can veto any with one word. A choice the user made in a question goes here too, marked `(user)`. A hard-to-undo pick with a clear winner, per `../../skills/make-plan/SKILL.md` step 6, ends `(hard to undo)`.

### Plan check

Written by `../../skills/make-plan/SKILL.md` step 9, only when a checker ran and did not fail, and always last in the file. The head line names each checker that ran and how many rounds it ran, joined by `; `. Then one line per finding: the correctness findings first, each as `Correctness F<n>`, then the design findings as `Design F<n>`, each in its checker's order, with one line of proof (`Proof: <file:line, or command and result>`) checked against the code in `BASE_WT`, and what became of it: `fixed`, with the ref of the block it changed; `asked you`, with the user's answer; or `kept`, with why the plan stands. A checker that found nothing: one line, `- Correctness none` or `- Design none`. The page does not show this block; the summary's `Plan check:` line points the reader to it.

## Done

The plan is done when every line below holds. A miss sends you back to facts or forks. `../../skills/make-plan/scripts/build_page.py` checks each block's form and limits, so no line here repeats them. A rule named in brackets with no file, as (Reuse), is a section or a bold rule of `slices.md`.

- Every `Used by` in `Proved` names a slice, a walk, or a `Decided` line. Every probe left the checkout's status as step 1 found it, and removed its own worktree.
- Every doc the facts round or a probe named is a `Docs` line in a slice, a `Decided` line that says why it stays, or an `Out of scope` line when it covers code no slice touches. A slice whose change makes a doc stale carries its `Docs` line.
- Every Done-when line has a Proof row; every row has a new test, an existing test, a one-time check, or a stated reason why none of them can see it; every row on a screen also has a walk, or says `none: under 1 s, no hook` (`screens.md` § UI walks).
- The new tests were picked once for the whole PR (`slices.md` § New tests): each guards a break that costs something and could really happen and that no other test catches, sits in the slice that makes it pass, and its line in the Review says how the break happens and its harm. Every slice with no new test, a delete slice apart, has a `Check:` line.
- Every seam is at a `file:line` seen this session, or at a file an earlier slice adds.
- Every `Then` is a literal.
- Every test green before its own change has a `Mutate:` line with a `file:line` and one edit; no test has both `Mutate:` and `Red:`; every race test has one of the two.
- Every refusal test takes a passing case's `Given` with one input changed, and its `Then` is the literal only its own check gives.
- Every Done-when line that an existing test already checks names that test: as its Proof row when it checks the whole `Then`, or as the file the new case joins. A `Then` checked at two seams has a `Decided` line that names the risk only the second seam has.
- Every test a slice lists keeps the test rules, or the repo rule that wins on its topic, and every behavior the test rules give a test has one, new or existing.
- Every `Change` names a `file:line` seen this session, or code an earlier slice adds, and a pattern to copy, per `slices.md` § Slices: the Standard's way first, or, in a rebuild, a `Decided` line that says why no pattern fits.
- Every job the change needs went through the reuse search, and each slice it found code for has its `Reuses:` line (Reuse). A plan that skipped the search has a `Decided` line that says the change adds no new logic.
- Every function, component, type, or file a `Change` adds has a `Decided` line naming the closest existing one and why it does not serve (Reuse), or saying the repo has nothing near it. A new module's line says what it hides, so it passes the deletion test; a new seam that swaps one thing for another has two adapters.
- Every `Change` that adds or changes data names its shape in the first slice that needs it, and no slice adds a flag or a branch at the side that the shape could hold (Shape first).
- Every part a `Change` touches fits its design, or has a `Decided` line, marked `(user)`, for its fork per Right design first: the rebuild (the new form, each caller moved, the old form deleted last, in the same PR) or the patch.
- Every `Change` that writes outside memory has a `Rerun:` Proof row, proved by a test that runs it twice when a bad second run could really happen and would hurt, else by a one-time check (Rerun and crash).
- Every target that two actors write has one target per actor, or a `Decided` line for its lock (One writer).
- Every part pulled out for two or more callers holds the whole run of steps they share, and each thing the new code decides is decided in one place (Whole run, One answer).
- Every check before a write, and every target that stays shared, has a `Race:` Proof row per interleaving that matters, proved by a test when the bug could really happen and would hurt, else by a one-time check; each test has its own `Then`, overlaps the writes at the seam, and carries `Red:` or `Mutate:` (One writer, Overlap).
- Dead code the facts round found is a delete slice, slice 1, whose `Change` lines only delete, each with the search that showed no caller in the code, in strings, in scripts, and in config; code that a search hit or a run-time name keeps has a `Decided` line that says why. No dead code found: no delete slice and no line about it.
- Every command in Facts came from CI, scripts, or README.
- `Standards` names where the rules live, the Standard first when the repo has one; every `Change` follows them, copies the way the Standard names where the code shows an `Old way:`, and adds no second way for a job under its `One way for each job`; a rule the copied line breaks is quoted.
- Every slice on a screen names its mockup frame and the component or screen it copies; every open look choice is under `Decided`.
- Every walk step names an exact label, route, key, or element, and does one action; every walk has a `Must not`; each `See` item is visible at the `Screen` size in the `Setup` state and names no value that follows the real clock; no two walks end in the same picture; every walk is named in a Proof row, and the row and the walk agree on which line it proves.
- Every walk's `Before` that names steps works on the base and says the exact state they reach.
- Every walk is in exactly one video; no two videos share a `Setup`; every walk's Proof row names its video and step.
- No Open line remains. Every big fork was put to the user and answered.
- Every `Decided` line marked `(hard to undo)` names the `file:line` that settles it, and the Review lists it under `Choices`.
- Every dependency a `Change` adds or bumps was asked as a big fork, and its `Decided` line is marked `(user)`.
- Gates name the existing tests on the touched seams.
- A `perf` plan: its `Pass rule` names a run count of at least 5, and the Proof row of the Target line names the `Command`.
- A plan of several tickets: its `Tickets:` line lists every ticket, in an order that respects every `Blocked by` edge.
- The Review's `Choices` lists every big fork.
- A `fix` or `refactor` issue: every rule of `type-variants.md` for its type holds.
- File changes has one row per file a `Change` or `Docs` line adds, edits, deletes, or moves, never a file a line only copies from, and each row names every slice that changes it.
