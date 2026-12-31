# Examples

**User:** `/triage the CSV export shows dates as big numbers`

Gate passes. An explorer fetches `src/orders/export.ts`, the date helper, its callers, the export test. Reading shows `export.ts:57` writes the raw `createdAt` and never calls `formatDate`, unlike line 49. One probe: the existing test with an ISO assertion fails on that field. Report with Category `Our code`. One fix, no open decision: no grill. End with ``Reply `file` for a ticket.`` The user says `file`: file-issue creates an XS `fix` ticket.

**User:** `/triage orders page is slow`

Gate passes. Metric and baseline are not stated: measure the page, p95 is 1.2 s. Target is the user's: one question, default "under 300 ms". A timer around the handler shows the orders query runs 41 times per page, 900 of the 1200 ms. Hot spot found. Batching the query cuts p95 to 450 ms, still short of 300 ms; reaching 300 ms needs either a cache that serves stale totals or dropping the live item count from the list. Batching has no user-visible trade-off, so settle it under `Decided`; the stale-cache vs drop-count choice changes what people see and no doc settles it (test 1), so send only that choice to the grill skill. After `Grill done.`, list the settled decisions and end with ``Reply `file` for a ticket.`` On `file`, file-issue creates the `perf` ticket with both in it.

**User:** `/triage login fails on my machine`

Where does it work: CI is green, a teammate is fine. Category `Local env`. Diff the env: `.env` lacks `AUTH_SECRET` that `.env.example` names. No code issue. Fix command on the clipboard. The setup docs never mention the variable: that is a `docs` ticket, so end with ``Reply `file` for a ticket.`` They do: say there is nothing to file, and stop.

**User:** `/triage downloads through the helper sometimes never end`

Gate passes. The helper's logs show the download gets almost every byte, then stops. A Sandbox is needed for a loop: `Renting a Linux Sandbox, about 30 min.` The loop runs the same download through the helper and through plain `ssh`: the helper path hangs 25 of 45 times, plain `ssh` 0 of 45. So the cause is in the helper process. That is a place, not a cause. Log lines at each step of the helper's path, in a throwaway worktree, and the loop again: the log line after the child's exit event never comes. More log lines between the last one that came and the first that did not, down to one line. Confirm it both ways. Report, then ``Reply `file` for a ticket.`` for the `fix`.

**User:** `/triage #42`

Read issue 42 with its comments. The body says "checkout button does nothing"; the last comment says it only fails in Safari. Gate passes, and "where it does not work" is already Safari. Go on at step 2. #42 is the origin: at step 11, in the same turn, file-issue rewrites it into the `fix` ticket: new title, new body, the old body kept under Original report. Same number, nothing closed.

**User:** `/triage something is off`

Gate fails. Ask: "What do you see, and where?" Stop.
