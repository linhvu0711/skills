# The report file

`scripts/build_report.py` reads one `report.json` and writes `report.html` beside it. It names each key that is missing or wrong, and keeps the old page. Every text is one or two short plain sentences.

| Key | What it holds |
|---|---|
| `repo` | `owner/name`, or `all projects` |
| `since`, `until` | the first and last day read, `YYYY-MM-DD` |
| `sessions` | `sessions` of `waits.py` |
| `waited_h` | `waited_s` of `waits.py` in hours, with one decimal |
| `main` | the main problem: `waiting`, `compute`, or `both` |
| `main_why` | why, with a number. Compute was fine: it says so |
| `machine` | lines: the cores and the memory, then how often the machine was near its limit, or why it keeps no history |
| `notes` | lines: the waits on CI, and the finds too small for a card. An empty list when there are none |
| `not_measured` | `what` and `why` of each bad command that did not run again or that failed |
| `not_read` | `what` and `why` of each log or harness that could not be read |
| `finds` | the finds, in any order: the page sorts them by win |

Each find:

| Key | What it holds |
|---|---|
| `title` | the problem, in a few words |
| `kind` | `slow`, `wait`, `twice`, `clash`, or `full` |
| `win` | `value`, a number above 0, and `unit`, `h` or `GB` |
| `risk` | `low`, `medium`, or `high` |
| `why` | the cause, with the counts from `waits.py` and the file that holds it |
| `measured` | `<median> s, median of 5, spread <low> to <high> s. <cores> of <all> cores, <peak> MB.`, and the same for the fix when it ran. Empty when nothing ran |
| `fix` | what to change |
| `home` | `owner/name` of the repo that holds the fix, or `machine` |
| `command` | for a `machine` find, the command the user runs, else empty |
| `known` | the open issue that covers the find, as `#31`, else empty |
