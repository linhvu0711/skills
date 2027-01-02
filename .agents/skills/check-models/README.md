# check-models

Prints which models rival the ones in this repo's [tier table](../../../core/subagents/model-tiers.md), by score and cost. It works only in a checkout of this repo, and no other repo gets it.

## Use it when

A new model came out, or you want to know if a pick in the tier table is still a good one. Type `/check-models` (`$check-models` in Codex). It takes no arguments and never starts by itself.

## What you get

One table row per tier: our best pick, the one with the highest FrontierCode 2.0 score, then its rivals. This is the table of 2026-12-31:

| Tier | Best pick | Rivals |
|---|---|---|
| 1 | GPT-6.1 Terra low: 24.5, $0.11 | Muse Ember 1.1 max: 29.7, $0.06 (at least 3 points more, costs no more) |
| 2 | Sonnet 5.6 medium: 48.2, $0.61 | None |

A rival does one of two things against the best pick:

- It scores within 3 points and costs at least 25% less.
- It scores at least 3 points more and costs the same or less.

It looks at Claude, GPT, Gemini, Grok, and Muse. A model shows once per tier, at its highest-scoring effort that meets a rule. A model with no listed cost is never a rival. When the best pick itself has no cost, the row says `not judged`. A pick the scores do not hold gets a line, as `no score: claude-haiku-5-5 high`.

When Priors cannot be reached, or its answer cannot be read, you get one `stop:` line and no table.

It changes no file. The 3 points and the 25% are named values at the top of `scripts/check_models.py`.

## Needs

- `python3`, `bash`, and `curl`.
- The network, for one request to Priors. It needs no key or account.
- From the core: [agents.sh](../../../core/subagents/agents.sh), which reads the tier table, and [scores.py](../../../core/subagents/scores.py), which reads the scores.

## Fits with

- [sync-harnesses](../../../skills/sync-harnesses/) checks that the models in the tier table still exist. This skill checks whether others are better.
- No other skill calls it; you start it yourself.

## Credits

The scores come from [Priors](https://mypriors.com/benchmarks/aa-frontiercode-2-0), which serves the [FrontierCode 2.0 results of Artificial Analysis](https://artificialanalysis.ai/evaluations/frontiercode-2-0).
