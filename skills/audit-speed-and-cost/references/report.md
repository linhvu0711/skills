# The report file

`scripts/build_report.py` reads one `report.json` and writes `report.html` beside it. It names each key that is missing or wrong, and keeps the old page. Every text is one or two short plain sentences.

| Key | What it holds |
|---|---|
| `repo`, `commit`, `date` | `owner/name`, the short SHA of the copy, and today, `YYYY-MM-DD` |
| `kind` | what the project is, as `web app` or `command line tool` |
| `currency` | the currency of every amount, as `USD` |
| `local` | why the app did not start on this machine, else empty |
| `providers` | per provider its `name`, and `read`: what was read, or why nothing was |
| `rounds` | how many rounds ran, 1 to 3 |
| `stopped` | empty while the search runs; `dry` when its last round found nothing new; `cap` when round three still did |
| `lines` | the three lines, below |
| `problems` | each suspect with a number, in the order found; add new ones at the end, so `P3` stays `P3` |
| `not_measured` | per suspect with no number, `what` it is, and what it `needs`, as `a Neon login, which you skipped`. The page writes `Needs` in front and the full stop |

## Lines

A problem gets a ticket when it passes one line. Each line has a `why`, its reason in this project's own numbers.

| Line | Keys | A problem passes when |
|---|---|---|
| `wait` | `ms`, `uses_month` | in one case, it saves `ms` or more on one use, that case comes `uses_month` times a month or more, and the saving is larger than the spread of both sides |
| `money` | `month` | it takes that much or more off the month's bill |
| `limit` | `percent`, `drop` | the limit is used to `percent` or more, and the fix takes off `drop` points or more |

## Problem

One mistake in many places is one problem: `places` lists them all, and every number covers them together.

| Key | What it holds |
|---|---|
| `title` | the problem, in a few words |
| `round` | the round that found it |
| `area` | the area whose helper found it |
| `mark` | `wait`, `money`, or `both` |
| `places` | each `path:line` |
| `cause`, `fix` | what the code does now, and what to change |
| `risk` | `low`: the same result, only faster or cheaper. `medium`: it changes something users may notice. `high`: it could lose data or break a feature |
| `ask` | the downside the user should weigh, as a question, else empty |
| `target` | the number to reach, in the metric and unit of the baseline |
| `method` | the tool, `median of 5 in turns`, the build, and what limits the number; for a count, where it was read and over which days |
| `known` | the open issue that covers it, as `#31`, else empty |

And at least one of these, each with its own numbers:

| Key | What it holds |
|---|---|
| `wait` | a list, one entry per case: `case`, in words; `before` and `off`, each the `median`, `low`, and `high` in ms, as it is and with the slow part off; `uses_month` |
| `money` | `before` and `after`, per month, and `sum`, the count times the price |
| `limit` | its `name`, and `before` and `after` in percent of it |
