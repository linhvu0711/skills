# audit-agent-speed

Times what your agents waited on in past sessions, runs the worst commands again to measure their CPU and memory, and shows what would give the most back. Then it grills you on the open choices and files the fixes as issues.

## Use it when

Your agents feel slow, your machine runs hot with a few of them at work, or commands fail because a disk is full. Type `/audit-agent-speed` in the repo. It reads the last 30 days of that project's sessions in Claude Code, Codex, and Antigravity. Name another span, such as `last 2 weeks`, or add `all projects`.

In T3 Code, typing it moves the chat to the model of this job's tier, [tier 4](../../core/subagents/model-tiers.md), and starts there with no word from you. The chat stays on that model when the job ends. Add `--here`, as in `/audit-agent-speed --here`, to keep the chat's model.

## What you get

An HTML report that opens in your browser as a local page. The top says how many hours agents waited, how many things there are to fix, and whether the main problem is waiting or compute. Each find is a card with its win in hours or GB, its risk, the cause, the measured time, and the fix. The biggest win comes first.

It looks for five things:

- **Slow commands.** A type check with no cache, or a test suite that starts from zero.
- **Sleep and wait loops.** An agent that sleeps 60 seconds again and again when it could wait for a signal.
- **Work done twice.** The same install or build, run again in one session.
- **Agents that slow each other down.** A command that takes far longer when another agent's heavy command runs beside it.
- **A full disk or memory.** Commands that failed on a limit, temp files kept in memory, and how often the machine was near its limit.

The time in a log is how long the agent waited, which can be more than the command took. So the skill runs up to ten of the worst commands again, five times each, one at a time, in a separate copy of the repo. The report gives the median, the spread, the CPU, and the peak memory. It never runs a command that pushes, deploys, writes to a shared service, or costs money. The report lists each of those as not measured, and also each command that failed.

Every find has a risk. Low gives the same result, only faster. Medium changes how agents or tools work. High could let a bug through, such as running fewer tests, and the skill always asks you about it.

Right after the report, a [grill](../grill/) asks about the open choices. You then see one change list, and on your `go` it files one issue through [file-issue](../file-issue/), or an epic through [file-epic](../file-epic/) for two or more. A fix in a skill goes to the repo that holds the skill. A setting of your machine is a command for you to run, with no issue. The skill changes no file in the repo.

When nothing is slow, it says so and stops.

## Needs

- `python3` and `git`, and session logs of at least one of the three tools.
- `gh`, logged in, to look for open issues and to file the fixes. Without it you still get the report and the change list.
- sysstat on Linux, if you want to know how often the machine was near its limit. Without it the report says there is no history.
- The tools the measured commands need, since they run on your machine.
- Sub-agents: explorers that look for each cause, per the reader job in `../../core/subagents/facts.md`, and the gap-checker, a second model that checks the grill's answers when there are two or more finds.
- A browser (`open` on macOS, `xdg-open` on Linux), with `curl` and `lsof` for the local server. Without a browser, the `to-artifact` skill (not in this repo) publishes the page instead.
- From the core: [find_all.py](../../core/sessions/find_all.py) and the session adapters, [base-tree.sh](../../core/git/base-tree.sh) for the copy, [home.py](../../core/git/home.py), [benchmark.md](../../core/perf/benchmark.md), [health-flow.md](../../core/clean-codebase/health-flow.md), and [open.md](../../core/page/open.md).

## Fits with

- Calls [grill](../grill/) on the open choices, then [file-issue](../file-issue/) or [file-epic](../file-epic/). The issues go through [make-plan](../make-plan/) and [ship](../ship/) like any other.
- [audit-ci](../audit-ci/) makes CI itself faster. When agents mostly wait on CI, this skill says so in one line and leaves it there.
- [audit-agent-sessions](../audit-agent-sessions/) reads what went wrong in a few sessions. This one only times them, so it can cover a month.
- [triage](../triage/) is for one slow thing whose cause you want now.
- No other skill calls it; you start it yourself.
