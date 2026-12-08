---
status: amends ADR-0019
---

# No Gate runs on the local machine

In `/build-and-prove`, each Gate that the PR's CI does not run runs in the run's Sandbox, in every plan. A plan with `UI: none` starts a Sandbox only when it has such a Gate. The local machine runs Coding only: each slice's test, typecheck, and lint. One exception stays as it was: a Gate the Sandbox cannot run, which `--on-local` names.

ADR 0019 let a plan with no UI run those Gates on the local machine. In one repo that Gate was the whole test suite. Alone it took about 4 cores and 2.9 GB for 4 minutes. On a 16 GB machine that several runs share, five runs in five weeks took 14 to 19 minutes each.

`core/github/ci-covers.sh` now reads a `paths` or `paths-ignore` filter under `pull_request` against the files the branch changes. Before, any filter made it answer `here` for every Gate. So a repo whose CI skips docs-only PRs ran its whole suite on the local machine, and CI ran it again.

We turned down sending each slice's test, typecheck, and lint to the Sandbox. Measured on 2026-12-08, one test file takes 0.2 to 8 s on the local machine. A run has about 13 such commands. Each would wait about 2 to 3 s more on a warm Sandbox, and a Sandbox kept alive between them costs $64 to $146 a month, by idle limit. ADR 0011 stands.
