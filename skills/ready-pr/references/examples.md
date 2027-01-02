# Examples

**User:** `/ready-pr 43` in the app checkout, on `feat/42-login`.

The PR is open, not a fork, head `d6221e2`. Tree clean on the branch, so `WT` is here. `ready.sh --watch` runs as a line-by-line watch. Minute 3: `RED test · workflow CI · step Run tests · FAILURE · …/runs/11/job/22`, a new group, one CI helper. Minute 5: a `THREAD` line, a Devin finding at `src/auth/login.ts:212`, one early judge. Minute 6: the helper returns `ours`, `src/auth/login.ts:212`, `parseDate` returns null on an empty field. Minute 10: a Bugbot thread on the same line, a second early judge; then the verdict, `BLOCKED` on the red check and two threads. All in: one CI finding. Validate with the CI finding and the two returns in hand: no judge runs, three findings, one cause, group `G1`, `fix here`. No question. One commit, both replies name it, fetch, one push. Round 2: the watch prints no line. Ready: `READY`. Report with the three findings and the one SHA.

**User:** `/ready-pr https://github.com/acme/shop/pull/61` in a chat with no checkout.

The checkout resolver finds the main checkout and tracks `origin/fix/57-export-date-iso` into `~/development/worktrees/acme/shop/fix-57-export-date-iso`. In T3 the thread moves to a worktree on that branch first. Then as above.

**Round 3** finds a thread whose fix means a new column on `users`.

A schema change: stop before the fix. One question to the user, `A` add the migration in this PR, `B` `fix later` as its own ticket. Wait.

**`ready.sh`** says `BLOCKED`, reason `merge state is DIRTY`, after main moved.

Rebase on `origin/main`; two hunks conflict; they are resolved per the shared conflict rules and the suite is green; `push --force-with-lease`. Step 3 again on the new head.

**A red `test`** fails in a file the PR does not touch.

The CI helper returns `base`: `origin/main` is not in `HEAD`. Step 4 marks the rebase; step 5 rebases on `origin/main` with the round's other fixes and pushes once. The next round's checks are green. Had the base not moved, the helper returns `flaky`: one rerun of the `test` job at once, while the bots still run. Red again, the watch prints a new `RED` line for the new attempt, the group's helper is back, so a new one reads it and says the same. Then one question, in the round's one message.

**Lint fails on three Node versions.**

Three `RED` lines, each `workflow CI · step Lint`: one group, one helper. It reads the three logs, finds the same error, and returns one line.

**PR 43 is under PRs 44 and 45**, and its merge state is `DIRTY`.

Rebase on `origin/main`, then force push, then `restack.sh`: it lists 44 on 43's branch and 45 on 44's, prints two `MOVED` lines, 44 first, and `RESTACK=moved 2`. The report's `Stack:` line names both URLs. Had 44 clashed, the move stops there with `CLASH` and the files; 45 is `LEFT`, not pushed.

**Codex and Cursor Bugbot** both review the repo.

Step 3's watch waits for Bugbot's check with CI; it ends grey, and its text says `Bugbot completed review`, so Bugbot reviewed `SHA`. Codex posts no check: a `SIGN comment chatgpt-codex-connector[bot] · new · …` line says `Running`. The watch ends with every check done, and § Review tools finds Codex still running on `SHA`, so the watch runs again with `--until-sign`. It ends at `SIGN comment chatgpt-codex-connector[bot] · edited · … :: Codex Review Summary: ✅ Completed`, and the whole comment names `SHA`, so Codex reviewed it too. `TOOLS` is Codex, Cursor Bugbot. A thread from either gets its early judge as it comes. Step 4 runs no local review.

**Neither tool reviews an XL PR.**

Bugbot's check ends grey, and its text says `Bugbot skipped this commit`. Codex's comment says the account is out of quota. Both did not review `SHA`, so step 4 takes the size: XL, review-pr runs. The report's third line is `Review tools: Codex (did not review: usage limit), Cursor Bugbot (did not review: skipped this commit) · review-pr: comment`. Had Bugbot said `completed review`, no local review runs, and the line names only Codex's reason.

**A new repo**, on its first PR, with a tool just turned on.

No list and no old PRs are read: the tool's check or comment is on the head within the minute step 3 waits first, so it is watched like the rest. A tool set to skip a push shows nothing, nothing waits for it, and it did not review.

**No review tool** reviews the PR.

§ Review tools finds none. On an L PR, step 4 runs review-pr on `SHA`; its report goes to step 5 with the people's threads for one run of validate-pr-reviews, one message, and one push, and the report's third line is `Review tools: none · review-pr: comment`. On an M PR whose diff makes no risky change, step 4 skips review-pr and the third line is `Review tools: none · review-pr: skipped (M)`. On an S PR whose diff changes session expiry at `src/auth/session.ts:40`, step 4 runs review-pr and the third line is `Review tools: none · review-pr: comment (S, risky: session expiry, src/auth/session.ts:40)`.
