# The report file

`scripts/build_report.py` reads one `report.json` and writes `report.html` beside it. It names each key that is missing or wrong, and keeps the old page. It adds up the machines and works out each find's percent, so no text gives one. Every text is one or two short plain sentences. A path is read from the folder of `report.json`.

| Key | What it holds |
|---|---|
| `spend` | the path of `spend.py`'s output on this machine |
| `scope` | `all projects`, or the project's name |
| `machines` | the other machines: `name`, and `totals`, the path of its `--totals` output, or `why` it was not measured. An empty list when there are none |
| `notes` | lines: what you saw that is no find. An empty list when there are none |
| `finds` | the finds, in any order: the page sorts them by saving and leaves out each one under 1% of spend |

Each find:

| Key | What it holds |
|---|---|
| `title` | the problem, in a few words |
| `kind` | `model`, `long`, `resumed`, `start`, or `output` |
| `saving_usd` | what the fix would have taken off the days read, in dollars, a number above 0 |
| `why` | the cause, with the counts from `spend.py` and the file that holds it |
| `fix` | what to change |
| `trial` | for a `model` find, the past jobs to run on the cheaper model and what must stay as good, else empty |
| `home` | `owner/name` of the repo that holds the fix, or `machine` |
| `command` | for a `machine` find, the command the user runs, else empty |
| `known` | the open issue that covers the find, as `#31`, else empty |
