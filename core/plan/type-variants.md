# Type variants

The shape in `plan.md` proves new behavior works, as a `feat` needs. Three types need other proof: a `fix` proves the old bug is gone, a `refactor` proves nothing changed, and a `perf` proves a number moved. The plan's `Type:` names it, the one place a plan says it: an issue's type, read per `../github/issue-rules.md` § Types, or for a plan of several tickets the type of the change as a whole. A `fix`, `refactor`, or `perf` issue adds the rules of its type below to every other plan rule, on the full path and the short one. A Step of a `ready-to-build` issue that breaks one of these rules is a choice the issue got wrong, and ends the short path as `ready-to-build.md` says.

## fix

The issue's What to build holds three lines: `Expected:`, `Actual:`, and `Repro:`.

- **Facts.** The facts round asks for the code the `Repro:` runs through on the base, the seam a test reaches it by, and the nearest test at that seam.
- **Proof.** Row 1 is the `Repro:`, word for word in the Done-when column; numbered steps go on one line, each keeping its number. The Done-when lines follow from row 2.
- **First slice.** Slice 1, or slice 2 after a delete slice. Its first test proves row 1. It runs the repro through a seam that exists on the base, never through a name a slice adds, so the test runs before any change. `Then` is the `Expected:` result, as a literal. A `Red:` line under `Then` is the `Actual:` result, as the failed assertion shows it on the base. A missing symbol, an import error, or a crash before the assertion is not red: the test must fail on its assertion, for the bug's reason. A purely visual bug (spacing, color, alignment) gets no first test, per test rule 4, Bug first: row 1's Test column says `none: visual bug, test rule 4`, and walk 1's before shot and its screenshot are the proof.
- **Tests.** The new tests are picked per `slices.md` § New tests, as for all work. The first test is usually the only new one. One more joins only for a different way the bug can happen, and a `Decided` line names that way.
- **Walk.** A bug a person sees on a screen gets walk 1, which proves row 1. Its `Before:` line holds the `Repro:` steps and the `Actual:` state they reach, so the before shot shows the bug, and its `See` is the `Expected:` state.

## refactor

The structure changes and the behavior does not.

- **Facts.** The facts round asks for the tests that cover the code the refactor moves, every caller of the old form, and, for a rename, every hit of the old name in strings, docs, and config.
- **Covering tests.** `Gates` names the existing tests that cover the code. They stay untouched and green from the first slice to the last, and the `Check:` of each slice with no lock test names the ones that cover it, or the check under **Proof with no lock test**.
- **Lock test.** Where a behavior that the test rules give a test has no test that covers it, per test rule 10, Lock tests, and the repo rules do not give it none, the first slice after any delete slice is a lock test alone, with `Change: none, a lock test`. It passes on the base and stays green to the end; its commit body says it was green before any change. Since it passes on the base, it has a `Mutate:` line (`slices.md` § Tests that can fail).
- **Proof with no lock test.** A refactor with no screen proves the behavior that gets no lock test by the checks the repo already runs: the Proof row's Test column names the typecheck, the build, and the covering tests under `Gates`, each that the repo has, plus one run of the command the moved code serves, when it has one, as `bash scripts/check.sh`. Its artifact is that run's output.
- **Callers.** Every caller moves to the new form, and the last slice deletes the old one, in the same PR.
- **Rename.** The search for the old name is a whole-word or call pattern, as `rg -n '\bBaseState\b'` or `rg -n 'released\('`, so `FakeBaseState` is no hit; it is scoped to the files it is about, by path or `-g`, so a private step of the same name elsewhere is no hit; and it runs once on the base copy when the plan is written. Each hit of that run is a `Change` or a `Docs` line, or a `Decided` line that says why it stays. `Gates` holds the search command and the base hits that may stay; after the change, any other hit fails the gate.

## perf

Read `../perf/benchmark.md` first: it says when a speed number can be trusted.

- The `Perf` block sits after `Facts`. Its `Metric`, `Command`, and `Before` come from the issue's `Baseline:` line.
- A perf issue with no `Baseline:` line gets one from a probe on the base copy, measured per the checklist. Its `Proved` line is the `Before`.
- The `Command` runs from the repo root, with the tools the `Platform` has.
- The `Pass rule` names its run count, at least 5 per side, and the issue's `Target:`.
- The Done-when line that names the Target is the perf Proof row. Its Test column is `Perf: <Command>`, and its artifact is `before → after`.
- The slices keep behavior the same, so the `Check:` of each names the existing tests at its seam, which `Gates` names too.
