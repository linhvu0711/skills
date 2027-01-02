<!-- template: the verdict on each finding of a PR review, one source. render.sh pastes it into the handoff PR rules under ## After the PR opens. Keep it free of executor blocks and of links to other files: the include pastes it raw. Edit here only. -->
| True | Ours | Worth | Verdict |
|---|---|---|---|
| no | any | any | `push back` |
| yes | ours | blocker, should | `fix here` |
| yes | ours | nit | `fix here` when the change is a few lines on a hunk already in the diff, else `won't fix` |
| yes | old | blocker | `fix here` when the fix stays on lines the PR already touches and inside the PR's plan scope, else `fix later` |
| yes | old | should | `fix later` |
| yes | old | nit | `won't fix` |

`likely` counts as `yes`. `fix later` is a GitHub issue; `won't fix` files none.

A risky finding is about security, privacy, login or permissions, money, a data migration or schema, data loss, a race, or a step that breaks when it runs twice. For one, any verdict but `fix here` is a question to the user first.
