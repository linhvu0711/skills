# A T3 thread moves to its worktree just before its first write

In T3 Code, a thread that writes code or docs for a PR moves into a worktree T3 made, just before it writes the first file. T3's side panel shows the branch and the changes of the worktree a thread is tied to, and it does not see one an agent makes with git. Before this, the panel showed `main`, `+0 -0` through a whole build. T3 closed a request to find such worktrees itself (pingdotgg/t3code#56553), so our skills tell it.

The move comes at the first write, whatever started the thread. We considered making the worktree when a thread starts. The launcher would then need the branch's name before a plan exists, and a chat that is already open would still need a second way. One shared step, `core/git/worktree.md`, holds the rule for every skill.

A thread keeps one worktree. Later work in it switches the branch there, from a fresh base. A new thread would lose the chat, and a second worktree would leave the panel on the first one. The folder keeps the first branch's name.

T3 can tie a thread to a worktree that is already there only when it starts the thread. So `/ready-pr` on a branch that has a worktree starts a new thread in it, and the old chat ends. No other launch names a worktree.

Only a branch that becomes a PR moves the thread. A base copy, a probe, and a bug's repro stay plain git worktrees.

## Consequences

- The move ends the turn, and T3 starts the next one. Claude Code and Codex keep their session. Antigravity starts a new one from T3's record of the chat, which can leave parts of a long chat out, so a run writes down where it is before it moves.
- T3 refuses the move while a helper or a background command of the thread runs. When it refuses for any reason, or the work is in another repo than the thread's project, the build goes on in a plain worktree and the chat says why the panel does not follow.
- After a merge the worktree stays, since the thread is still in it. The next `/clean-worktrees` from another chat removes it.
