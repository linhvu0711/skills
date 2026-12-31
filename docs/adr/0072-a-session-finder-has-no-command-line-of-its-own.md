---
status: amends ADR-0016; superseded by ADR-0102
---

# A session finder has no command line of its own

Each harness adapter gives `find(scope, query)` and returns rows in the shared shape. ADR-0016 kept each finder's own command line because the one-tool skills ran the finders directly. The owner archived those skills on 2026-11-26. After that, only the shared adapter module ran a finder, and it needed a translate step per harness. That step filtered the day window twice and lost the `until` date. So we removed the finders' own flags and the `flags`, `title`, and `current` parts of the harness record. A harness is still one folder.
