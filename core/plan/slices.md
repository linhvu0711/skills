# Slices and tests

How the plan proves each line, picks its new tests, and cuts the work into slices. It fills the `Proof`, `Seams`, and `Slices` blocks of `plan.md` § Shape.

## Proof

One row per Done-when line, verbatim. The race rows (§ One writer) and the rerun rows (§ Rerun and crash) follow them, each cell starting `Race:` or `Rerun:`. The Test column names the row's new test, the existing test, or the one-time check, or says why none of them can see the line. A row on a screen also names its UI walk and the video step that shows its `See`, even when it has a test and the test passes: the test proves the code gives the right output, the walk proves a person sees it right, at the real width, in the real colors, with the real dialog. A row with no test, no check, and no reason is a gap; a row on a screen with no walk is a gap, except a state under about 1 s with no hook to hold it (`screens.md` § UI walks): its UI walk column says `none: under 1 s, no hook`, and its test or one-time check is the proof.

A Done-when line with no new test has a Proof row all the same: the existing test that covers it, or a one-time check, such as one run of the script. The build runs each command a Proof row names as a Gate, and a Gate passes on exit 0, so the command exits 0 only when the line holds: a search that must find nothing is `rg -n 'old' <path>; [ $? -eq 1 ]`, since `rg` exits 1 for no match and 2 for an error. A case counts as seen in real use only when the issue shows it happen, as its `Repro:`, `Seen:`, or a `Known` line does; a Done-when line says what to build, not what was seen.

## Seams

A seam is public: something a caller, a user, or a client reaches without knowing the inside. Prefer the seam the repo already tests. A new seam goes under `Decided`, with the seam it copies. A new seam that is a public API is hard to undo: sort it per `../../skills/make-plan/SKILL.md` step 6. A new seam that swaps one thing for another (an interface, a port, a client passed in) needs two adapters, such as the real one and the test fake. One adapter is a hypothetical seam: the code calls that one thing direct.

## New tests

Picked once for the whole PR, after the Proof rows and before any slice is written. Walk every case: each Done-when line, each unhappy path, each second run (§ Rerun and crash), and each interleaving (§ One writer). Ask three questions of each, per test rules 1, Worth a test, and 12, Fewest tests:

1. What does the break cost?
2. Which everyday steps lead to the break, or who has seen it?
3. Which test, an existing one or one already picked, catches it?

The break costs something, someone has seen it or everyday steps lead to it, and no test catches it: a new test, given to the slice whose change makes it pass. With no answer to question 2, or for every other case that gets no new test: the existing test that covers it, else a one-time check. No kind of case gets a test by default. A repo rule that says which code or which cases get a test wins.

A row or a check added to an existing test is a new test here. A delete slice's tests are old ones or a search, so they are not. The Review's `New tests` part lists each one with how the break happens and its harm. A pick that changes while the slices are written changes the list too.

## Slices

One per change, in tracer-bullet order. A slice lists every new test (§ New tests) its change makes green, and nothing else: a test that would be green without a change of its own belongs to the slice that covers it, not to a slice of its own. A slice with no new test has a `Check:` line in place of a `Test`: the existing test or the one-time check that proves it, and what it shows. `Then` is a known literal: a value from the issue, the spec, or a worked example. `Change` names a line you saw this session and a pattern to copy, or, in a rebuild with no pattern that fits, a `Decided` line that says why; describing a shape the code already shows is waste. The pattern to copy is the way the Standard names for the job when it names one, and a line that follows it; with no rule there, or no Standard, the nearest existing pattern. Where the code near the change shows a way the Standard marks `Old way:`, the `Change` copies the way the Standard names. A new module passes the deletion test: delete it, and its complexity comes back in its callers. A module that only passes a call on fails it; the callers call the code under it. Its `Decided` line says what it hides. A new dependency is a big fork, per `../../skills/make-plan/SKILL.md` step 6, asked and answered before the `Change` names it.

An unhappy path is built in the same slice as the happy path of its seam, as a rule, and gets a test only when § New tests gives it one. A case that does not apply is an `Out of scope` line that says why. A case that applies and gets no test stays in its slice's `Change`, with no `Out of scope` line. A case name says what the code does, as in `exports one order as CSV`, never how it does it, as in `calls formatRow once`.

Mocks only at borders, named in `Given`. A database the repo owns is no border when the repo has a test database: the test runs on it. A border the repo already mocks: read the Standard's Tests area first; a rule there for that border is the mock to write, and a mock it marks `Old way:` is replaced by the one it names. With no such rule, copy the repo's mock. A border the repo has never mocked: decide the shape here, one function per outside call and the client passed in, and write it in `Change`. `Change` follows the rules under `Standards`. A rule the copied `file:line` breaks, or one no line shows, is quoted in `Change`.

Each stale doc is a `Docs` line in the slice whose change makes it stale, so the code and its doc land in one commit. The line names the `file:line`, or the new file, and what the doc says after the slice, as exact as a `Change`. A doc that is wrong on the base about code a slice touches goes in the first slice that touches that code. A doc that is wrong about code no slice touches is not this plan's: it goes under `Out of scope` with its `file:line`. A doc the facts round found that stays true goes under `Decided`, one line, with why. An overturned ADR is one `Docs` line, per `../adr/adrs.md` § Overturning an ADR: the edit in place, or the deletion with each link to the file fixed. `Docs` lines need no test and no Proof row, unless a Done-when line is about the doc. Each entry under the issue's `## Docs to write` is a `Docs` line in the slice whose change makes it true, its text copied word for word: the words were agreed, and the plan does not write them again. An entry already true goes in slice 1. A new ADR is `docs/adr/<next>-<slug>.md`: the builder takes the next free number on its base when the slice runs.

### Reuse

A `Change` calls or widens the code the repo has for a job before it adds its own, when that code's design fits (Right design first): a helper, a component, a type, a fixture. The reuse search, `../../skills/make-plan/SKILL.md` step 5, finds that code. When nothing fits, the slice adds new code, and a `Decided` line names the closest one and quotes the line that keeps it from serving. Never bend a match to a job it does not fit.

`Reuses:` is the record of what the search found for the slice, its tests' setup too. One line per match, above `Change`: its `file:line`, and what it does here. `none, D<n>` when the slice writes the job new, with the `Decided` line that says why. A slice the search had no job for, such as a delete slice, has no such line.

### Tests that can fail

A test proves a line only when it can go red. Four rules hold for every test a slice lists.

- **Mutate.** A test the builder sees green before its own change has a `Mutate:` line under its `Then`: one `file:line` the test reaches, and one edit there that turns it red, such as `>` to `>=`, or the check taken out. Two kinds are green before their change: a refactor's lock test (`type-variants.md` § refactor), and a test whose behavior the base already has, such as an unhappy path an existing check already refuses. `Mutate:` and `Red:` never sit on one test: `Red:` is a fix's first test, red on the base. Every other race test (Overlap) carries `Mutate:`, even when it is red before its change: once it is green, its `Mutate:` edit opens the race again and turns it red.
- **Refusals.** A test whose `Then` is a refusal (an error, a rejection, an empty result, `false`) takes the `Given` of a passing case with one input changed, so only that input can make it refuse. Its `Then` holds the literal only its own check gives: the message, the error code, or the field it names, never a bare `400`, `throws`, or `false` alone. A refusal whose check is on the base has a `Mutate:` line that takes that check out. In a race test (Overlap) the passing case is the one write alone, and the changed input is the second write that overlaps it.
- **One seam per Then.** One `Then` is checked at one seam. The facts round names each existing test that already checks a Done-when line, at any level. One that already checks the whole `Then` is the line's Proof row, and no new test is planned for it. One that checks part of it gets the new case in that test's file or table. A test of one `Then` at two seams needs a `Decided` line that names the risk only the second seam has, such as a process boundary or a real transport. A UI walk beside a test is not a second test (§ Proof).
- **Overlap.** A race test (§ One writer) makes the two writes overlap at the seam where the race lives: it calls the store or the function that checks and writes, and holds the first write open between its check and its write with a database trigger, a hook, or a fake that waits, while the second runs. Two requests through a test harness that serves one request at a time run one after the other, so such a test stays green on the broken code. A race test always carries one of the two lines: `Red:` when it is a fix's first test, else `Mutate:` with the edit that opens the race again, such as the lock, the unique key, or the check in the same transaction taken out.

### Right design first

The plan first says what each part the work touches would look like if it was built today for every job it has, the new one too. The facts round brings the signs that the current design is wrong: a flag or a branch for one case, the same logic in two places, a caller that works around the part, a new need that fits only at the side. The design fits: the plan extends it by the simplest change that keeps the code clear. The design does not fit: the part is rebuilt, a big fork per `../../skills/make-plan/SKILL.md` step 6, where the patch is the lower option with what it costs later. A rebuild is slices in this order: the new form, each caller moved to it, and last the old form deleted, all in the same PR. The simplest path then decides how: the fewest parts moved, each slice green on its own.

### Shape first

A `Change` that adds or changes data names its shape before its logic: the type, the table, or the file or key format, in the first slice that needs it. A new need goes into that shape as if it was there from the start. A flag, a mode, or one more branch for the new case at the side, where a wider type or model would hold it, is planned again. A new kind of ID gets its own type. Data from outside is parsed into a type at the edge. A type that a schema, a spec, or a generator already defines is taken from there, never written by hand.

### Rerun and crash

A `Change` that writes outside memory (a file, a row, a remote call) reads what is there and writes only the difference. A file is written under a temp name, then renamed into place. So a second run, and a run after a crash, end in the same state. Each such `Change` gets one Proof row after the Done-when rows, its Done-when cell starting `Rerun:`, as in `Rerun: a second import adds no row`, and one line in `Works when`. § New tests picks its proof: a test that runs the step twice, with the end state as its `Then`, only when a bad second run could really happen and would lose money or data or give wrong access; else a one-time check that runs it twice.

### One writer

Two actors that write one target (a file, a key, a row) each get their own target, joined when it is read. A lock is planned only when one shared target must stay, and its `Decided` line says why.

A target that stays shared, by a lock or by design, still races: two actors reach it in the same moment. Two shapes show it: a check before a write (a cap counted, then a row inserted), and two writes of one key (two tabs save one record, two adds of one name). Each interleaving that matters gets its own Proof row after the Done-when rows, its Done-when cell starting `Race:`, as in `Race: both adds pass the 300 cap check before either inserts`, and one line in `Works when`. The interleavings that matter: both actors pass the check before either writes; both write the same key; one removes what the other writes. § New tests picks its proof: a test only when the bug could really happen and would lose money or data or give wrong access; else a one-time check. A test sits in the slice whose change closes the race, has one `Then`, the end state after both writes, as in `300 items; the second add refused with "list is full"`, and follows § Tests that can fail, Overlap.

### Whole run

A part pulled out for two or more callers holds the whole run of steps they share. Write down what each caller still does around the call: two callers that still run the same steps in the same order still hold a copy, so those steps move into the part, and each caller keeps only the steps that differ.

### One answer

Each thing the code decides (a state, a kind, a list of cases) is decided in one place, and every other part that needs the answer asks that place. New code asks that place and never decides again by a rule of its own. A second place on the base that decides the same thing by its own rule is a sign of a wrong design, per Right design first.

### Delete slice

Dead code the facts round found in the area the ticket touches is deleted first, alone, so the new code is built on the simpler base and nothing copies the old way. Code is dead only when a search shows no caller in the code, in strings, in scripts, and in config, and nothing can call it by name at run time (a route table, a plugin list, a name built from a string). A hit on any search, or a name that can be called at run time, keeps the code: a `Decided` line names it and says why it stays. The delete slice is slice 1, headed `Slice 1, deletes dead code: <area>`. Its `Change` lines delete and do nothing else, each with the search that showed no caller. A doc that names the deleted code is a `Docs` line in it. Its tests are the existing tests under `Gates` that cover the area, each with `Given: the base`, `When:` the command that runs it, and `Then: pass, before and after the delete`. When no Gate covers the area, its one test is the search: `Given: the base`, `When:` each search from its `Change` lines, and `Then: before the delete, hits only in the code it deletes; after it, no hit`. This test alone changes across the delete, and the builder runs it on both sides. It proves no Done-when line. The tracer bullet is the first slice after it. No dead code found: no delete slice and no line about it.
