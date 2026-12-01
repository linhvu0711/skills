# Fix conflicts

Read this when a merge or rebase stops on conflicts. These rules set how each hunk is resolved; the git steps are yours.

- Learn why each side changed before you resolve a hunk: its commit message, its PR, its issue.
- Keep both intents. When they cannot both stand, keep the side the merge or rebase is for, and name the trade-off in your report. Add no behaviour that neither side had.
- Resolve every hunk and finish what git started; never abort.
- Run the repo's checks before you continue. Fix what the resolution broke, then finish the merge or the whole rebase.
