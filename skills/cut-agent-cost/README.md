# cut-agent-cost

Adds up what your coding agents cost, finds why, and shows what would save the most. Then it grills you on the open choices and files the fixes as issues.

## Use it when

Your plan runs out early, or the bill is higher than you expected. Type `/cut-agent-cost` in any folder. It reads the last 30 days of every chat on this machine, in Claude Code, Codex, and Antigravity. In T3 Code it also asks each machine you linked. Name a span, such as `last 2 weeks`, or say `this project` to read only the repo you are in.

In T3 Code, typing it moves the chat to the model of this job's tier, [tier 4](../../core/subagents/model-tiers.md), and starts there with no word from you. The chat stays on that model when the job ends. Add `--here`, as in `/cut-agent-cost --here`, to keep the chat's model.

## What you get

An HTML report that opens in your browser as a local page. The top says what the agents cost, how many things there are to fix, and the biggest saving. Each find is a card with its saving, its cause, and its fix, the biggest first. A find under 1% of the total is left out.

It looks for five things:

- **A model too strong for the job.** A helper that only looks up facts runs on Opus at high effort.
- **Long chats.** A chat grows past 200,000 tokens, and every request sends all of them again.
- **Chats resumed after the cache was gone.** You come back after lunch to a big chat, and the next request pays full price for all it holds.
- **A heavy start.** Each chat begins with the tool lists of two servers nobody uses.
- **Large tool outputs.** A test run prints 40,000 characters, and they stay in the chat to its end.

For a cheaper model, the skill does not tell you to switch. It names about five past jobs to run again on the cheaper one, and the ticket makes the switch only when the results are as good.

Below the finds, tables show where the money went: by harness, model, project, skill, and helper, and how much of it ran in T3 Code or outside. With T3 Code there, its own count stands beside ours, with how much of each plan is used.

Costs are at API prices. On a plan you pay less, so read them as shares, not as your bill. Savings overlap, since a shorter chat also makes a cheaper model save less. Do not add them up.

Right after the report, a [grill](../grill/) asks about the open choices. You then see one change list, and on your `go` it files one issue through [file-issue](../file-issue/), or an epic through [file-epic](../file-epic/) for two or more. A fix in a skill goes to the repo that holds the skill. A setting of your machine is a command for you to run, with no issue. The skill changes no file.

When nothing costs much, the report says so, and the run ends there.

## Needs

- `python3`, `git`, and a network connection. Prices and model scores come from the web. Without prices, only T3 Code's count is left, and without scores the skill names no cheaper model.
- Session logs of at least one of the three tools. A harness this repo has no reader for shows T3 Code's count, when it has one.
- `gh`, logged in, to look for open issues and to file the fixes. Without it you still get the report and the change list.
- T3 Code, if you want its count, your plan limits, and your other machines. A linked machine needs this repo's skills installed. One that is off or has no such skill is listed as not measured. Each one starts a small chat, which is archived after it answers. It sends back totals only, with no project, skill, or path.
- Sub-agents: explorers that look for each cause, per the reader job in `../../core/subagents/facts.md`, and the gap-checker, a second model that checks the grill's answers when there are two or more finds.
- A browser (`open` on macOS, `xdg-open` on Linux), with `curl` and `lsof` for the local server. Without a browser, the `to-artifact` skill (not in this repo) publishes the page instead.
- From the core: [find_all.py](../../core/sessions/find_all.py) and the session adapters, [scores.py](../../core/subagents/scores.py), [home.py](../../core/git/home.py), [harness.md](../../core/subagents/harness.md) § T3, [health-flow.md](../../core/clean-codebase/health-flow.md), and [open.md](../../core/page/open.md).

## Fits with

- Calls [grill](../grill/) on the open choices, then [file-issue](../file-issue/) or [file-epic](../file-epic/). The issues go through [make-plan](../make-plan/) and [ship](../ship/) like any other.
- [audit-agent-speed](../audit-agent-speed/) reads the same logs for the time agents waited. This one reads them for what they spent.
- [audit-speed-and-cost](../audit-speed-and-cost/) is about what your app costs to run, not your agents.
- No other skill calls it; you start it yourself.

## Credits

Model scores and costs per task come from [Priors](https://mypriors.com/benchmarks/aa-frontiercode-2-0), which serves the [FrontierCode 2.0 results of Artificial Analysis](https://artificialanalysis.ai/evaluations/frontiercode-2-0). Token prices come from [LiteLLM](https://github.com/BerriAI/litellm)'s public price list, `model_prices_and_context_window.json` (MIT).
