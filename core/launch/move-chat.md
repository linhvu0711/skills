# Move this chat to the job's model

Shared by the skills whose job has a tier: grill, triage, ship, ready-pr, complete-task, and each audit skill and cut-agent-cost. A skill the user types in a chat on another model moves the chat to the job's model and goes on there. The new model reads the whole conversation, and the chat stays on it when the job ends.

It runs only when all three hold. Otherwise go on to the skill's next step, and print nothing:

- You are in T3, per `../subagents/harness.md` § T3.
- The user's own line started this skill. A skill that another skill runs keeps the chat's model.
- The line does not hold `--here`, which keeps the chat's model. A thread that a skill starts gets it.

## Steps

1. **Line.** The one your caller made, else `bash ../route/job-model.sh <harness> <skill>`, with your harness as `claude`, `codex`, or `antigravity`. Settle it by `launch-t3.md` step 1, which gives the place, the model, and the effort, and holds a note when the line took its fallback. A `stop:` from either is a failed change here: step 4.
2. **Compare.** Read this chat's model and options with `t3_thread_configure` and no arguments; hold them as the old ones.
   - The line's place is not this chat's: change nothing, and tell the caller `Another place`. Only `/ship` can get this answer.
   - The same model and effort: go on to the skill's next step. Print nothing, or, with a note, `Model: <model> <effort> · <note>`.
3. **Move.** Three calls, in this order:
   - `t3_thread_list`, for its `currentThreadId`.
   - `t3_thread_configure` with no `threadId` and `modelSelection: {instanceId: <the place's providerInstanceId>, model: <model>, options: {<its effort option>: <effort>}}`. When only the effort changes, `options` also holds the chat's other options as they are.
   - `t3_thread_send` with `threadId: <currentThreadId>`, `mode: "queue"`, and as `message` the user's line with its `/<skill>` or `$<skill>` written as `$<skill> --here`. A line that named the skill in words gets `$<skill> --here ` in front.

   Then print `Model: <old model> <old effort> → <model> <effort>`, with ` · <note>` when step 1 held one, and end the turn. The queued line starts the job on the new model, with no word from the user.
4. **Failed.** The model could not be found, read, or changed, or the line could not be sent. If the model did change, put the old model and options back with `t3_thread_configure`. Print `Model: staying on <old model> <old effort>: <why>`, with ` · <note>` when step 1 held one, and go on to the skill's next step in this turn.

Printed models use their short name: the one word of the id that is not the maker's family name or a number. Two versions of one model get their full ids.
