# Launch a T3 thread

Shared by every skill that starts a command in a new T3 Code thread. The caller holds a JSON line with `model`, `effort`, `fallback`, `path`, `worktree`, `thread_title`, and `message`, as run-in-t3's kickoff script prints it. `fallback` is null, or the `model` and `effort` the work runs on when the line's model cannot. `worktree` is null, or the folder of a worktree that already holds the branch the thread works on. This file starts the thread from that line with T3's tools. A `stop:` line below ends the caller's run: nothing started. A caller that starts several threads runs steps 1 to 3 for each line, then step 4 once.

## Steps

1. **Model.** A line with no `model`: skip this step. The new thread takes this thread's model and effort. Else call `orchestrator_capabilities` with `search` set to the model. The place whose models hold the id is the provider, and that model's effort option names the key the effort goes in (`../subagents/harness.md` § T3). Two places hold it: take this chat's own. T3 does not map a short name, so you map it: take the first model whose id holds that word between its dashes. A full model id passes as is.

   The model cannot run for a reason **Next try** in `../subagents/facts.md` § Skill agents names that shows before the start: its place is off, T3 lists no such model or no such effort for it, or it is in Antigravity and your mode is not `full-access`. Then, with a `fallback`: take its model and effort in place of the line's, set `fallback` to null, hold the note `on <fallback model>: <why>`, with both models by their short names, as `on <fallback model>: <line's model> needs full-access`, and do this step again. With none: say `stop: T3 cannot run <model> <effort>: <why>` and stop.

   **Codex out.** A line that still has a `fallback` and runs in Antigravity is small work that uses the Antigravity quota. When Codex cannot run, the line takes its fallback the same way, so the Antigravity quota is left for the checkers (`../../docs/adr/0013-one-tier-table-picks-every-model.md`). Check once per run, for all such lines:
   - The `orchestrator_capabilities` answer shows Codex off: the note is `on <fallback model>: Codex is off in T3`.
   - Else run `python3 codex_usage.py`, the script next to this file. `CODEX=out`: the note is `on <fallback model>: Codex is out of quota`. `CODEX=ok`: the line stays as it is. `CODEX=unknown`: the line stays as it is, and you show the script's `warn:` line.
2. **Project.** Call `t3_project_list`, and page with `nextCursor` until a project's `workspaceRoot` equals `path`. Hold its `id`. None: say `stop: no T3 project for <path>` and stop.
3. **Thread.** One `t3_thread_launch`:
   - `projectId`: the id from step 2
   - `title`: `thread_title`
   - `message`: `message`
   - `modelSelection`: `{instanceId: <the place's providerInstanceId>, model: <the id from step 1>, options: {<its effort option>: <effort>}}`; leave it out for a line with no `model`
   - no `runtimeMode`: the thread takes your mode, and T3 gives a thread no mode above its starter's.
   - `workspaceStrategy`: `{type: "existing_worktree", worktreePath: <worktree>}` when `worktree` is not null. Else leave it out: the thread moves to a worktree itself, just before its first write (`../git/worktree.md`).

   An error or no reply: call `t3_thread_list` on that project before you try again, so you do not start the thread twice. Its title is there: it started.
4. **First turn.** For each thread whose line still had a `fallback` when it started. **Next try** names one more reason a model cannot run, after the start: a first turn that fails at once. A first turn in Antigravity fails about a second after it starts when the quota there is out, and the thread stays open. After the last launch, call `t3_thread_wait` on the last such thread with `timeoutMs: 45000`. A timeout means its turn still runs, so go on. Then read each such thread's latest run: the wait's answer for that thread, `t3_thread_read` for the others. A run that `failed`: read its error item's title, archive the thread with `t3_thread_organize`, `action: archive`, and its `threadId`, and run steps 1 and 3 again with the fallback's model and effort and `fallback` null. Hold the note `on <fallback model>: <line's model> failed: <error title>`. The archive failed: go on, and add `, old thread not archived` to the note. The new thread's link takes the old one's place.

Done when each line's thread runs or its stop line is said, and you hold each running thread's `link` and its note, if it has one.
