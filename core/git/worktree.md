# The worktree a run writes in

Shared by every step that makes a branch for a PR. The caller holds `<owner/repo>`, `<branch>`, and `<base>`, the branch a new one is cut from, and gets `WT`, the folder it writes in. Run this just before the first write, not earlier. A worktree whose branch never becomes a PR, such as a base copy or a probe, is plain git and never comes here.

T3 Code's side panel shows the branch and the changes of the worktree a thread is tied to, and T3 does not see one an agent makes with git. So in T3 the thread moves into a worktree T3 made, and keeps that one: later work switches the branch there. A move when the thread starts would need the branch's name before a plan exists.

`checkout.sh` is the script next to this file. `WT` is the path after `WORKTREE=` in the line it prints. A `stop:` on its stderr: show it and stop, unless the caller says more. A `worktreeinclude:` line names the git-ignored files it copied into the worktree, or skipped: show it and go on.

## Pick

Outside T3, per `../subagents/harness.md` § T3: § Plain.

In T3, hold three things:

- what `t3_worktree_status` gives: `attached`, `worktreePath`, `branch`, and `projectWorkspaceRoot`
- `MAIN`: the path after `MAIN=` in the line `bash checkout.sh main <owner/repo>` prints
- `HELD`: what `bash checkout.sh holder <MAIN> <branch>` prints, the folder that has the branch checked out, or nothing

Take the first case that holds:

1. **Another repo.** `projectWorkspaceRoot` is not `MAIN`: § Plain. `<why>` is `this thread's project is another repo`.
2. **This thread's worktree has the branch.** `HELD` is `worktreePath`: `bash checkout.sh <owner/repo> <branch>`.
3. **Another folder has the branch.** `HELD` is any other path. `/ready-pr` run on its own, in a chat that has not worked in that folder: § New thread. Else § Plain, and `<why>` is `<branch> already has a worktree`.
4. **This thread has a worktree.** `attached` is true: `bash checkout.sh <owner/repo> <branch> --base <base> --in <worktreePath>`. It switches the branch there. Uncommitted changes stop it, and nothing is switched. Then call `t3_worktree_status` once more, so the panel reads the new branch.
5. **This thread has none.** § Move.

## Plain

`bash checkout.sh <owner/repo> <branch> --base <base>`

In T3, say `T3 panel stays on <shown>: <why>`, with `<shown>` the `branch` the status gave, as `T3 panel stays on main: this thread's project is another repo`. Then go on: the work is the same, and only the panel does not follow it.

## Move

1. **Nothing runs.** T3 refuses the move while a helper or a background command of this thread runs. Wait for each to end, or stop one the run no longer needs. One that must go on: § Plain, and `<why>` names it.
2. **Name.** T3 makes only new branches. `<name>` is `<branch>` when `bash checkout.sh branch-at <MAIN> <branch>` prints `nowhere`, else `<branch>-move`.
3. **Note.** The move ends this turn, and T3 starts the next one in the new folder by itself. Some harnesses go on from T3's record of the chat, which can leave parts out. So write in chat where the run is: the command as the user typed it, the plan's path, the ship mode, the step you are in and the next one, and each value a later step needs that no file holds, such as a doc text not written yet.
4. **Move.** The last call of the turn is `t3_worktree_handoff` with `branch: <name>`, `baseRef: <base>`, `startFromOrigin: true`, and `runSetupScript: false`, since the caller installs what it needs. An error: § Plain, in this turn, and `<why>` is T3's message in a few words.
5. **Next turn.** Do § Pick again: it is case 2 now, or case 4 after a `-move` name. After a `-move` name, delete that branch too, `git -C <MAIN> branch -D <branch>-move`: it holds no commit of yours. Then go on from the note, in the same turn.

## New thread

T3 ties a thread to a worktree that is already there only when it starts the thread.

1. `bash checkout.sh <owner/repo> <branch>`. Its `stop:`, as on uncommitted changes, ends the run before a thread starts.
2. Follow `../launch/launch-t3.md` steps 1 to 3 with this line: `path` is `MAIN`, `worktree` is `HELD`, `thread_title` is `#<n> <the PR's title>`, and `message` is `$ready-pr --here <the PR's URL>`, with the other options the command had, as ` --leave-above`. It has no `model` and no `fallback`. A `stop:` there, or an error: § Plain, and `<why>` is its reason.
3. Follow `../launch/settle-t3.md`. Say `Moved to <link> · <branch> has a worktree there`, then that file's last line, and end the run.
