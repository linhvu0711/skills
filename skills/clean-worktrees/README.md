# clean-worktrees

Removes the git worktrees whose PRs are merged, with their branches, deletes merged branches that have no worktree, and lists every other worktree with the reason it stays.

## Use it when

A PR merged and its worktree is still on disk. Type `/clean-worktrees` in the repo (`$clean-worktrees` in Codex). `/clean-worktrees all` also goes through every repo with a worktree under `${WORKTREES_ROOT:-~/development/worktrees}`, in `<owner>/<repo>/<branch>` folders or the older `<repo>/<branch>`, and under T3 Code's own worktree folder. The skill only runs when you call it.

## What you get

It looks at every worktree of the repo, wherever it is on disk. A worktree is safe to prune when it is clean, its PR is merged on GitHub, and its branch tip is the PR's last commit. Those go without a question: the worktree with `git worktree remove`, the branch with `git branch -D`. A clean branch with no PR whose tip is in the default branch is safe too; its branch goes with `git branch -d`, and when git refuses, the branch stays and the report says so. A repo with no GitHub remote gets only that git test, and only `-d`. A repo with no `origin/HEAD` keeps all its worktrees, with the reason `no origin/HEAD`, since it has no default branch to test against. `-D` needs both proofs: the PR is merged, and the tip is its last commit. A local branch that no worktree holds gets the same test and the same flag, and its delete prints a `deleted branch` line. The script never checks the default branch or a checked-out branch. A free branch that stays prints nothing, unless its PR merged at another commit or git refused to delete it: then a `kept branch` line names it. Every other worktree stays, listed with one reason: uncommitted files, an open PR, a PR closed without a merge, a merged PR whose tip moved after it, commits not on GitHub, no PR, a detached HEAD, a lock, or `in use by <command> (pid <n>)`: a live process, such as a terminal pane's shell, has its working folder in it. A worktree in use stays even when you name it. The check sees only the processes of your own user, and it looks again just before the first removal, so a shell opened while it waits on GitHub still counts. Where the in-use check cannot run, a first line says so, and the rest runs as before. The worktree you run it from stays too, and the main checkout is never touched. Each line shows the worktree's size on disk, or `(size ?)` when it cannot be read, and a last line, `freed <total>`, adds up what was removed.

```
kept ~/development/worktrees/acme/app/feat-7-search (412M): PR #159 open
removed ~/development/worktrees/acme/app/feat-42-login (1.2G), branch feat/42-login deleted (-D)
freed 1.2G
```

To remove a kept worktree, name it: "remove X". Its uncommitted files go with it, and its branch goes only when git allows. Entries whose folder is gone are cleared with `git worktree prune`, and the report says how many. No worktree to prune: one line, `nothing to prune`.

## Needs

- `git`.
- `du`, for each worktree's size.
- `origin/HEAD` in each repo. `git clone` sets it; `git remote set-head origin --auto` sets it later.
- For the in-use check, `/proc` on Linux or `lsof` on macOS; both come with the system.
- `gh`, signed in, for the PR of each branch: one call per branch. When `gh` fails (not signed in, no network), it removes nothing and says so, with gh's last error line.

## Fits with

- [ship](../ship/) ends with `After merge: /clean-worktrees` for the worktree it built in, and runs its script after its merges in ship mode `merge`. [ship-set](../ship-set/) and [ship-stack](../ship-stack/) run the script once their issues are merged.
- It removes what `../../core/git/checkout.sh` or T3 Code makes for [ship](../ship/) and [ready-pr](../ready-pr/), and reads each repo's worktree list and GitHub repo through it, so an origin set through a git `insteadOf` alias, such as `gh:acme/app`, counts as GitHub.

## Credits

The idea came from the worktree-cleanup playbook and `worktree-audit.sh` in pstack, in [cursor/plugins](https://github.com/cursor/plugins/tree/main/pstack). Idea only; none of the text.
