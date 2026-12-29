# Review rules

Every pull request in this repo is reviewed on three axes: **Logic**, **Scope**, **Standards**. The axes are independent. Run each one on its own, all three at once when you can. Keep their findings apart. A finding belongs to one axis, and no axis outranks another. How you hand findings back (inline comments, one summary comment, a review verdict) is your call. What you check is fixed here, after the repo rules, which come first per `../coding-standards/repo-rules.md`.

The diff is `git diff <base>...HEAD`, three-dot, against the merge base. Read the whole diff once per reviewer, even one that holds only part of an axis's checks.

## Logic

Does the change work, and does it break anything? Seven checks on every PR:

1. **New paths**: every new branch, loop, and return does what the code around it needs. Trace each one with a concrete input.
2. **Edges and errors**: empty input, null, the boundary value, and the failure of every call that can fail. Each one is handled, or the PR says why it is not.
3. **Regressions**: every caller of changed code still gets what it expects. Find the callers. Changed signatures, return shapes, and side effects are where regressions live. A grep for the changed name misses callers that write it as text: names in data formats (JSON or YAML keys, wire fields), database columns, and flags (command-line flags, feature flags, env vars). Search for those too.
4. **Security**: injection, missing auth checks, secrets in the diff, unsafe deserialization, path traversal. Anything that touches user input or credentials gets read twice.
5. **Data**: migrations run backwards, no write can half-complete, no path loses data.
6. **Tests**: judged by the test rules, which come after the Logic rules. A change to a behavior the test rules give a test has a test that fails without it, a new one or one that was there. Ask for a missing test only when it would catch a real bug in such a behavior that no other test catches, never one check per constant, label, or switch case (test rule 11, Review asks). Any other Done-when line needs no new test: an existing test or a one-time check, with its result in the PR, proves it (test rule 12, Fewest tests). A test edited so it passes is a finding. So is a test that would still pass if every function it imports returned `undefined` (or the language's empty value): it proves nothing. Ask too whether each test keeps passing when only the inside of the code changes and its behavior stays the same. A test that breaks then checks how the code works, not what it does: that is a finding. So is a test that checks which of the repo's own functions the code called, how many times, or in what order (`toHaveBeenCalledWith` on a module the repo owns), and a test that mocks a part the repo owns. A new test that breaks a test rule is a finding, and its fix names one move: fold it into an existing test, delete it, or move it to the right layer. A new test far longer than the bug or behaviour it guards, when a shorter test fails on the same bug, is a finding, and its fix says what to cut or fold. A change the repo rules give no test needs none, and that is not a finding; a test they rule out is a finding. A case counts as seen in real use only when the PR's task, any part of it, shows it happen.
7. **Fix at the cause**: a new guard, null check, or catch whose only job is to hide a failure, with no cause named, is a finding. So is a new API or path added while the old one stays with only internal callers and no issue to remove it. That second part does not apply when outside users depend on the old API. For each new guard, ask whether the state it handles is legitimate: can a correct caller or a real input reach it? If it should never happen, the guard hides the bug that makes it happen; the fix belongs at that cause.

Performance is a check only when the diff touches a hot path or a loop over data.

Done when all seven checks have run against every hunk and each finding cites a file and line.

## Scope

Does the change match the task, and nothing more?

The task is, in this order: the linked GitHub issue and its parent epic; if none, the PR description; if neither, report "no task found" and flag only clear creep.

1. **Creep**: behaviour in the diff the task did not ask for. A hunk with no task line is a Creep finding. Name it and quote the task.
2. **Missing**: what the task asked for that the diff does not do, or does in part.
3. **Extra work**: recommend more work only when it is tight to this PR, the same files or the same feature. Before you recommend, check whether something already covers it: a sibling issue in the epic, an open issue, a TODO in the code. Covered means you name the issue and move on. A recommendation about code the PR did not touch is out. With no issue tracker, skip the coverage check and say so.

Done when the report lists every hunk of the diff next to the task line it serves, flags every hunk with no task line as creep, and every recommendation carries the task line or the coverage check.

## Standards

Does the change fit how this repo writes code?

The repo's rules for this axis are under `## Repo rules` below, from the repo rules and the ADRs about the change. Cite the rule for each finding. Skip anything a linter or formatter already enforces.

When `CODING_STANDARDS.md` is missing, the code next to the diff is the standard and the smell list below is the floor. Say once in the review: "no CODING_STANDARDS.md; run /audit-coding-standards".

Smell list (Fowler, _Refactoring_ ch.3, plus eighteen for code agents write). Each is a judgement call, labelled "possible", and a written repo rule always wins over it:

- **Mysterious Name**: the name hides what it does or holds.
- **Duplicated Code**: the same logic shape in more than one hunk.
- **Feature Envy**: a function that reads another object's data more than its own.
- **Data Clumps**: the same few fields travel together and want a type.
- **Primitive Obsession**: a string or number standing in for a concept.
- **Repeated Switches**: the same switch on the same type, again.
- **Shotgun Surgery**: one change scattered across many files.
- **Divergent Change**: one file edited for several unrelated reasons.
- **Speculative Generality**: an abstraction or hook the task did not need.
- **Message Chains**: `a.b().c().d()` the caller should not know about.
- **Middle Man**: a function that only delegates.
- **Refused Bequest**: a subclass that ignores most of what it inherits.
- **Split State**: two places write the same state, or each keeps its own copy of it.
- **Two Ways**: two ways to do the same job, so new code copies whichever it finds first.
- **Left Behind**: code the diff made unused (a function, an import, a flag, a file) is still in the code. An old way kept next to its new one is `Two Ways`.
- **Importable Internals**: other modules can import a module's internals, so they turn into its interface.
- **Hand-Synced List**: the same items listed in more than one place and kept in sync by hand.
- **Could Be Simpler**: the diff keeps branches, helpers, or layers that a restructure would delete, or wraps an existing helper instead of using it.
- **Misplaced Check**: a check on data our own code made, while data that comes in from outside (a user, a file, a network reply) goes unchecked, or is used with no parse into a type.
- **Growing If Chain**: an if/else chain that gets one more branch for each new case.
- **Twin Flags**: two true/false values that must stay in sync, where one value with named states would do.
- **Narrating Comment**: a comment that says what the code does, not why it does it.
- **Unsafe Rerun**: a step that breaks or doubles data when it runs twice, or that a crash leaves half done (a temp file, a lock, a half-written record) in a state the next run takes as done.
- **Wrong Shape**: code that works around a data shape that does not fit the job: a loop to find what a map would key, fields packed into one string, the same value turned back and forth.
- **Bolted-On Case**: a new need added at the side as a flag, a mode, or one more branch, where a change to the model would make it part of the design.
- **Mixable IDs**: two kinds of ID with the same plain type, so one can pass where the other belongs.
- **Hand-Copied Type**: a type written by hand that a schema, a spec, or a generator already defines.
- **Lock First**: a lock, a retry, or a doc rule added so two writers can share one target, where each could write its own.
- **Moved, Not Removed**: a step pulled out into a shared part while its callers still run the same steps around the call, in the same order. Write down what each caller still does around the call: two callers that still run the same steps still hold the copy, and the shared part should hold the whole run.
- **Two Answers**: one thing (a state, a kind, a list of cases) decided in two places, each by a rule of its own, so the two must agree. For each thing the diff decides, search the code for another place that decides it.

Done when every hunk has been read against the rules and each finding cites a rule or names a smell.
