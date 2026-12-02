# Subagent gate

The gate is one script, `subagent-gate.sh`, that Claude Code, Codex, and Antigravity run before a tool call. It reads the call and allows it or blocks it with a message that names the rule.

## The rules

- The main agent is blocked in one case only. In T3, its first start by name of a helper whose first try is not its own harness is refused, and the message names the try and says to start it through T3. A second start by name of the same helper in the same chat goes through and runs on the last try, the harness's own model, for when no try can run.
- A subagent whose agent file is in this repo may start another one, by name or through T3, only when that file lists the `Agent` tool, and only a shared agent: the explorer or the runner. Today only make-plan's two checkers list it. So a checker can start the explorer, the scope reviewer cannot, and the explorer cannot start a third level. A plain subagent, or an agent the repo does not ship, may start any helper; its harness's depth limit caps it.
- A helper that T3 starts runs as a chat of its own. When T3's record marks the chat as a subagent and its task's first line is `Agent: <name>` for an agent file here, the gate applies that file's rules, as for a helper started by name. It asks T3 once per chat, gives up after 2 seconds, and lets the call through when the lookup fails. A chat with no such line, or a name with no file here, is not checked.
- A subagent whose agent file lists neither `Edit` nor `Write` may not use a file edit tool. No agent file in this repo lists them today. The runner and the walker still write their own files through the shell, as their instructions allow. A plain subagent, or an agent the repo does not ship, is not checked.
- A payload the gate cannot read is let through, so a broken gate never stops the main work.

## Where it runs

The hook lines at the top of `subagent-gate.sh` say where.

- Claude Code: a `PreToolUse` hook on `Agent`, `Task`, `Edit`, `Write`, `MultiEdit`, `NotebookEdit`, and T3's start tool `mcp__t3-code__delegate_task`, run as `subagent-gate.sh claude`. A start through T3 starts the agent its task's `Agent:` line names.
- Codex: a `PreToolUse` hook on `spawn_agent`, `Agent`, `apply_patch`, `Edit`, and `Write`, run as `subagent-gate.sh codex`. Codex runs a new or changed hook only after you trust it: at the next start it shows "Hooks need review"; pick "Trust all and continue". In T3, Codex runs through one shared app server that does not carry T3's thread id, so for the main agent's check the gate reads the chat's log, whose first line names `T3 Code` as the app that opened it.
- Antigravity: a `PreToolUse` hook on its file write and edit tools, `invoke_subagent`, and T3's start tool, run as `subagent-gate.sh antigravity`. Antigravity has no agent files, so only a helper that T3 starts is checked there.

## How it gets there

`scripts/link.sh` writes the Claude Code and Codex entries, and the Antigravity entry in its `skills-hooks` plugin, from the gate's hook lines on each commit, checkout, merge, and rebase in the main checkout. It changes only the entries that run a hook of this repo, so your other hooks stay.

## Not covered

- A Codex helper that T3 starts, since T3 gives Codex no thread id, and a helper on Devin, which runs no hook of ours. Such a helper is read-only by its instructions only.
