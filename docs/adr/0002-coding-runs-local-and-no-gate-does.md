# Coding runs on the local machine, and no Gate does

In build-and-prove, each slice's test, typecheck, and lint run on the local machine. The PR's CI runs each Gate it covers, and the run's Sandbox runs the rest. Three other splits look simpler, and we turned each down:

- **Coding in the Sandbox too.** A run has about 13 such commands. Each waits 2 to 3 s more on a warm Sandbox, and one kept alive between them costs $64 to $146 a month, by idle limit (measured 2026-12-08).
- **Gates on the local machine.** Several runs share it. One repo's full suite takes 4 minutes alone, and took 14 to 19 minutes in each of five shared runs.
- **Every Gate in the Sandbox.** CI runs the same Gates again on the PR, which cost about 7 minutes a job. Running them during the walks saves nothing either: an e2e suite can start its own app on the walker's port and change the walker's data.

The cost: a Gate that CI covers turns red only after the PR opens, and ready-pr fixes it then.
