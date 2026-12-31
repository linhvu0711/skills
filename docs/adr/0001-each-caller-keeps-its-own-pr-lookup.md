# Each caller keeps its own branch-to-PR lookup

Several skills find the PR of a branch, and one shared lookup module looks like the obvious clean-up. We turned it down, because the rules differ on purpose. make-pr wants the open PR, so it can update it. `prune-worktrees.sh` wants the newest PR in any state, because a merged PR is what makes a worktree safe to prune. review-pr and validate-pr-reviews take the PR the user names. Each lookup is one `gh` command, so a module over them would hide nothing.
