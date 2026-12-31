---
name: check-models
description: "Print the models that rival our best pick in each tier, by FrontierCode 2.0 score and cost, and change nothing. Use when the user types /check-models or $check-models in this repo."
disable-model-invocation: true
---

Paths in this skill are relative to its real folder: the one that holds this `SKILL.md`, after links are followed, as `realpath` prints it. Before you run or read one of them, put that real folder's absolute path in front of it.

This skill only reports. A swap in `../../../core/subagents/model-tiers.md` is the user's call, in work of its own.

1. **Run.** `python3 scripts/check_models.py`. It reads the picks through `../../../core/subagents/agents.sh` and the scores from Priors.
2. **Report.** Exit 0: the reply is the script's stdout word for word, the table, each `no score:` line, and the `Scores:` line with its links, and nothing more. Any other exit: the reply is the `stop:` line from stderr alone.
