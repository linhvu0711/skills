# Put a number on a suspect

`../../core/perf/benchmark.md` says when a time can be trusted; read it first. This file says how to get one for each kind of suspect.

## A time

1. **Path.** Time the whole path the person waits on, from their click or command to the answer they see, not the slow part alone.
2. **Cases.** Time normal use, then each hard case that fits the suspect (§ Hard cases). Each case is one entry of `wait`.
3. **Switch-off test.** In the throwaway copy, take the slow part out and leave the rest: return a fixed answer in place of a query, skip the import, drop the script from the page. The answer may be wrong; the path must still end. Then check that it did end, since an error is fast.
4. **Turns.** Run the copy as it is and the throwaway in turns, five times each or more. Both are built and started the same way, each on a port of its own, with the same data and the same cache state. One warm-up run per side first, left out of the numbers, unless the first run is the case.
5. **Limit.** Profile one separate run to name what limits the time.
6. **Undo.** `git -C <throwaway> checkout -- .` before the next suspect, and build again.

The gap between the two medians is the most a fix can save. The target sits above the switched-off time, since the real fix still does some work.

| Path | Tool |
|---|---|
| A route | `curl -s -o /dev/null -w '%{http_code} %{time_total}\n' <url>`, in seconds |
| A page | a hidden browser, per `../../core/subagents/harness.md`, and the page's own timing: `performance.getEntriesByType('navigation')`, the largest paint, and the time from a click to the change it makes |
| A query | the route or job that runs it. For the limit, the database's own plan on the local data, as `EXPLAIN (ANALYZE, BUFFERS)` in Postgres, which runs the query |
| A job | the command that runs it once, on a day's worth of data |
| A command | the shell's `time`, or `perf_counter` around it; its memory with `/usr/bin/time -v` on Linux or `/usr/bin/time -l` on macOS |

## Hard cases

| Case | How to make it |
|---|---|
| An account full of data | seed one account at the size of the largest real one, from the providers' row counts; with no such number, 100 times the normal one, and say so |
| A slow network | the browser's network limits, as `Network.emulateNetworkConditions`, at 400 ms and 1.6 Mbit/s |
| A slow phone | the browser's CPU limit, as `Emulation.setCPUThrottlingRate` at 4, in a 390 px wide window |
| A cold start | a new process, and an empty cache |
| Many at once | the number of requests the live app has at its busiest, sent to the local copy |
| A big input | the largest file or folder a user would give a command |

## How often

`uses_month` is how many times a month a person meets that case, over all its places. Take it from the provider's request counts. With no count, estimate it and start `method` with `Uses estimated:` and what the estimate rests on.

## A count

A cost with no time to test, such as log size, stored data, or calls to a paid API:

1. **Count.** Read how many, or how much, over 30 days from the provider. For one the provider does not split by cause, count it on the local copy for one use and multiply by the uses.
2. **Price.** The plan's own price for one more, after what the plan includes. A cost inside what the plan includes saves no money; it can still be near a limit.
3. **Sum.** `before`, `after`, and the sum in words, as `80 GB at 0.50 USD a GB`.

A limit counts the same way, as the share of it used now and after the fix. The memory of a command is a limit too: its share of the smallest machine it must run on.
