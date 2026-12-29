# One strict test rule for all work

A new test stays only when it guards a break that costs something and no other test catches that break. This held for bug fixes; it now holds for all work. An existing test or a one-time check, with its result in the PR, proves every other Done-when line. The plan picks the new tests for the whole PR before any slice is built, and each one names the harm it guards against.

We turned down a test for every Done-when line, and tests written per slice and cleaned in the last commit: the first adds tests that guard nothing that matters, and the second spends time on tests that go away. Races and repeat runs get no exception. The cost: a case shown only once can break later with no test to catch it.
