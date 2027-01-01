# One tier table picks the model of every subagent, main job, and audit

Each subagent, main job, and audit skill names a tier, and `core/subagents/model-tiers.md` gives each company's model for it, so a model swap is one cell. These parts have reasons the table does not show:

- **A checker tries another company first.** A model rates its own family's work too well.
- **The subagent gate refuses the first start by name.** The rule to try the other company first was written down, and every run skipped it: 18 of 18 walker runs in three days. A pass word would not help, since the agent can add it without trying. The second start goes through.
- **Small ship work runs on Neon in Antigravity.** That quota would go to waste. When Codex is out, the checkers need it, so small work leaves Neon.
- **A job typed in a chat on another model changes that chat's model.** The new model reads the whole talk. T3 refuses a change to another harness while a turn runs, so that work starts a new thread.
- **A skill gets a tier only when it is long, needs judgment, and usually starts a new chat.** The chat stays on the job's model, so a small skill typed mid-chat, such as capture, would leave that talk on a weaker model. The audits pass: each can end in a grill, which runs on tier 4 when typed alone but on the chat's model inside another skill.
- **Difficulty sets the effort, and Size does not.** A big file move needs little thought, and a small change to a shared format needs a lot. The plan checkers still start by Size, since the rework they save grows with it.
- **No helper tries Devin.** The owner stopped paying for it. To bring it back, add a `devin` column to the tier models, a row to the In use table, and `devin` to each try order that should use it. `git log -S devin -- core/subagents/agents.sh` finds the code that `agents.sh` and sync-harnesses need again.
