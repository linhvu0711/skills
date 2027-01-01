# audit-speed-and-cost

Finds what makes your app's users wait and what your code makes you pay for. It measures each problem before it reports it, and shows the biggest savings first. Then it grills you on the open choices and files the fixes as issues.

## Use it when

Your app feels slow, your hosting bill went up, or nobody has looked at either since launch. Type `/audit-speed-and-cost` in the repo. It takes no argument, since it audits the whole project.

In T3 Code, typing it moves the chat to the model of this job's tier, [tier 4](../../core/subagents/model-tiers.md), and starts there with no word from you. The chat stays on that model when the job ends. Add `--here`, as in `/audit-speed-and-cost --here`, to keep the chat's model.

## What you get

First it names the services your project runs on, such as Vercel or Neon, and says which ones it can read. For each login it lacks it gives you the command, and you log in or say skip. It only reads usage, limits, and bills there. It changes nothing on them, and it sends no test request to your live app.

Then one helper per area reads your code and those numbers and names suspects. A web app gets helpers for the database, the network, the screen, background jobs, and bills. A command line tool gets start time and memory.

A suspect is a guess until it has a number. The skill runs your app on your machine from a copy of the repo and times each suspect five times, in normal use and in the hard cases, such as an account with 5,000 orders or a slow phone. It switches the slow part off in a second copy and times the same path again. The gap is the most a fix can save. Log size and paid calls have no time to test, so they show a count and a price.

New helpers search again until a round finds nothing new worth fixing, for three rounds at most.

You read the result on an HTML page:

- **What counts here.** Three numbers that decide what gets a ticket: how much waiting a person notices, how much money matters on your bill, and how close to a plan's limit is close. Each has its reason, and you can change any of them. The list of problems follows.
- **Problems.** Each card says whether the problem costs waiting, money, or both, and shows the place in the code, the times or the price, the fix, the target, and the risk. Low risk gives the same result faster. Medium changes something users may notice. High could lose data or break a feature.
- **Too small for a ticket**, one line each.
- **Not measured**, with what each suspect needs. A suspect behind a login you skipped is here.

If your app does not start on your machine, the page says so and holds only what the services' own numbers can show.

Right after the page, a [grill](../grill/) asks about each fix with a downside, such as a page that may show data a minute old. You then see one change list with the target of every ticket, and on your `go` it files one issue through [file-issue](../file-issue/), or an epic through [file-epic](../file-epic/) for two or more. Each issue holds the number now and the number to reach. The skill changes no file in your repo.

When no problem is worth a ticket, it says so and stops.

## Needs

- `git` and `python3`, and what your app needs to run on your machine, with made-up data.
- A login, or a read-only token in an env var, for each service you want it to read. [providers.md](references/providers.md) lists the command for each of 13 services; for any other it reads the docs. On AWS and Google Cloud some reads cost a little money, and it asks first.
- `gh`, logged in, to look for open issues and to file the fixes. Without it you still get the page and the change list.
- Sub-agents: its own suspect-finder, one per area, and the gap-checker, a second model that checks the grill's answers when there are two or more finds.
- A browser (`open` on macOS, `xdg-open` on Linux), with `curl` and `lsof` for the local server. Without a browser, the `to-artifact` skill (not in this repo) publishes the page instead.
- From the core: [base-tree.sh](../../core/git/base-tree.sh) for the copy, [benchmark.md](../../core/perf/benchmark.md) and [fix-order.md](../../core/perf/fix-order.md), [facts.md](../../core/subagents/facts.md), [health-flow.md](../../core/clean-codebase/health-flow.md), and [page.py](../../core/page/page.py) with [open.md](../../core/page/open.md).

## Fits with

- Calls [grill](../grill/) on the open choices, then [file-issue](../file-issue/) or [file-epic](../file-epic/). The issues go through [make-plan](../make-plan/) and [ship](../ship/) like any other.
- [triage](../triage/) is for one slow thing you already noticed.
- [audit-ci](../audit-ci/) is for slow CI runs.
- No other skill calls it; you start it yourself.

## Credits

The idea comes from two prompts by Theo ([t3.gg](https://t3.gg)), the first inspired by Tobi Lütke. Both are in [this list of coding agent prompts](https://flaviocopes.com/coding-agent-prompts/). Thanks to both. Idea only; none of the text.
