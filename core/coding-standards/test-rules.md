<!-- template: the shared test rules, one source. The plan rules, the plan checkers, the review rules, and audit-coding-standards read it; render.sh pastes it into the handoff rules, and review-pr pastes it into the Logic review. Keep it free of links to other files: the paste is raw. Edit here only. -->
## Test rules

These rules say which tests to write and how. A repo rule on the same topic, from the repo's agent files or its Standard, wins over the rule here. Cite a rule by number and name, as test rule 5, Real signal.

1. **Worth a test.** A behavior gets a test only when it can break, the break costs something (money, access, saved data, data from outside, or a fixed bug that comes back), and the break could really happen: someone has seen it, or everyday steps lead to it. A double click, a retry, and a crash halfway count as everyday steps. When you cannot name the steps or who saw it, the case gets no new test. Code that runs twice, and two actors that change one target at once, get a test only when the bug could really happen and would cost one of these. No test for what the type checker proves, simple code, fixed text, or wiring.
   Why: each test costs upkeep, so it must guard a break that could really happen and carries a real cost.
2. **Cheapest layer.** Each behavior is tested once, at the cheapest layer that fails when the bug is there. Real parts when they are fast. Logic moves out of slow UI and is tested alone. A browser test only for what needs a browser: layout, focus, pointer input.
   Why: one result tested at two layers doubles the upkeep and slows the suite.
3. **Extend first.** Extend before you add: a new case is a row or a check in an existing test or table. A new test only when no case fits. Setup or a check that two tests share is written once: one helper each test calls, or one table row per case. Each test still makes its own data, per rule 6.
   Why: one place holds each behavior, and the suite grows by lines, not files.
4. **Bug first.** A logic, data, or protocol bug gets a failing test first, then the fix. A purely visual bug (spacing, color, alignment) gets before and after screenshots and no test.
   Why: a test of a visual detail breaks at each restyle and catches nothing.
5. **Real signal.** A test waits on the real signal: an event, a promise, a queue item. It uses a fake clock for time and dates. No sleeps, polling loops, retries, or longer timeouts. A skipped test carries an issue number and a reason.
   Why: a wait on time passes on a fast machine and fails on a busy one.
6. **Own data.** Each test makes its own data and removes it at the end. No test shares a variable or a file with another. Side effects stay in a temp folder or a test database.
   Why: shared data makes tests pass alone and fail together.
7. **Result, not steps.** A test checks the result, not the steps.
   Why: a refactor that keeps the behavior must not break it.
8. **Can fail.** A test must be able to fail: one small code edit turns it red.
   Why: a test that stays green on broken code proves nothing.
9. **Fakes at the edges.** Fakes only at the edges: an outside service, the clock, randomness. The project's own modules stay real, and so does its own database when it has a test database.
   Why: a fake of your own code tests the fake.
10. **Lock tests.** A refactor adds a lock test only for a behavior these rules say gets a test, and only when no test covers it.
   Why: no test is written only to be deleted.
11. **Review asks.** A review asks for a missing test only when the test would catch a real bug in a behavior these rules say gets a test, and no other test catches it, never one check per constant, label, or switch case.
   Why: a review that asks for more brings back the tests these rules leave out.
12. **Fewest tests.** In all work, this rule wins over each rule that asks for more tests. A new test stays only when it guards a break that costs something and could really happen, per rule 1, and no other test catches that break. Prove everything else, each other Done-when line too, with an existing test or a one-time check, and put its result in the PR description. Keep test code as small as it can be while still proving the change. A bug fix usually needs one test; add more when they catch a different way the bug can happen. Extend an existing test or add a table row before writing a new one. Reuse existing setup, and keep each test clean and easy to read: never cram unrelated checks into one test to save lines. Before the PR opens, reread the tests the branch adds, and remove each one that would only fail when another already does.
   Why: each extra test is more to review and keep, and it catches nothing new.
13. **Every order.** The test of a race, when rule 1 gives it one, runs the two actions in every order, or in many random orders, not only the order that broke.
   Why: a race breaks in an order nobody picked, so a test of one order proves little.
