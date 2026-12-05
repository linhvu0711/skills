# ship always makes one PR

`/ship` used to end several issues, or an epic, as a stack of PRs with one layer for each ticket. `make-plan`, `build-and-prove`, and `build-in-cloud` each carried the layer rules. Now `/ship` ends as one PR whatever it is handed. Several issues or an epic become one plan and one PR, on the base branch or on the PR or branch named with `on`. Work that should land as several PRs is a set, and a skill that runs a set starts one `/ship` thread for each ticket. So one skill owns the order of a set's PRs, and one `/ship` run is one diff to read.

`ship` keeps one step that a caller can switch on, the place command. After the build `ship` asks that command for its base and obeys the answer. With no caller the step does not run.
