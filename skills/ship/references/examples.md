# Examples

**User:** `/ship https://github.com/acme/shop/issues/57` on Opus; #57 is a `[fix]`, size S, `ready-to-build`, no screen. The plan's Review block has no risk.

make-plan runs its short path and writes the plan. Step 2 picks `ready`: `small fix, no schema or API, no risk in the plan`. Summary printed, no page, no wait. `Route: local (no UI)`. build-and-prove: worktree `~/development/worktrees/acme/shop/fix-57-export-date-iso` from `main`, no Sandbox in Coding, this session builds, every slice test on the local machine. CI runs `pnpm test`, so it is left to CI; `pnpm lint` runs in a Sandbox started for it. `BUILT fix/57-export-date-iso`, `Walks: none (no UI)`. make-pr opens PR 61 with the proof folder's `Proof` part. ready-pr: `READY https://github.com/acme/shop/pull/61`. Report, with `Ship mode: ready · small fix, no schema or API, no risk in the plan` above the `READY` line.

**User:** `/ship #88` in a T3 thread on Opus xhigh; #88 has no labels, and the small-ship switch names Neon in Antigravity.

§ Model sizes it S and rates it medium, writes `labeled #88 size/S` and the rating, and the Router gives gemini-4-neon medium. Antigravity is another place, so it starts `#88 Export orders` on Neon with `/ship --here #88`, archives the old thread since it held only the command, prints `Moved to <link> · gemini-4-neon medium · size S` and `Archiving this chat.`, and ends. Nothing is planned in the first thread.

**User:** `/ship #90` in the same kind of thread, on Sonnet medium in Claude; #90 is `size/L` and `difficulty/hard`.

The Router gives claude-opus-5-6 high, in the same place. § Model changes this chat's model, queues `$ship --here #90` in it, prints `Model: sonnet medium → opus high`, and ends the turn. The next turn starts by itself on Opus high, reads the whole chat, and plans #90. The chat stays on Opus high when the run ends.

**User:** `/ship --ready https://github.com/acme/shop/issues/42` on Sonnet; the plan has three UI walks and two videos.

The user typed the mode: `ready`. The plan's Blast radius lists a new column; you would have picked `review`. The worry is held. `Route: local (3 walks)`. build-and-prove builds in this session, the walker films two videos, round 2 passes. make-pr attaches the screenshots and videos. ready-pr readies PR 44. Report: `Ship mode: ready (set) · plan adds a column; I would have asked for a review`.

**User:** `/ship https://github.com/acme/shop/issues/70 #71 #73`; #70 is an epic, and the plan's Blast radius flags a new auth check on #73.

make-plan writes one plan, `# Plan: #71 Team entity`, with `Tickets: #71 #73`. Step 2: #73 needs a look, so `review`. The page opens; the summary has `Ship mode: review · #73 adds an auth check` above the `Say go` line. Nothing is built. The user says `go`. `Route: local (no UI)`. build-and-prove builds both tickets on `feat/71-team-entity` from `main`. make-pr opens PR 72 on `main`, its issue line `Closes #71, closes #73`. ready-pr readies it. One report block, no merge, with `Ship mode: review · #73 adds an auth check`.

**User:** `/ship --review https://github.com/acme/shop/issues/57`.

The user typed the mode. The page opens; the summary has `Ship mode: review (set)` above the `Say go` line, and the run waits. The user says `S2: keep the JSON export as the default`. The `.md` changes, the page is rebuilt with `v=2`, the summary shows again. The user says `go`: the base copy is removed, `Route: local (3 walks)`, and the run goes on as `ready` does. The report ends `READY https://github.com/acme/shop/pull/43`, and its `Ship mode:` line is `Ship mode: review (set) · none`. The merge is the user's.

**User:** `/ship https://github.com/acme/shop/issues/57`; at the wait (the agent picked `review`) the user says `stop`.

The base copy is removed. `Stopped: nothing built. Plan: ~/.agents/artifacts/plan/plan-acme-shop-57.md`. No worktree, no PR.

**User:** `/ship --merge https://github.com/acme/shop/issues/57`; #57 is a `[fix]`, size S, no screen.

The user typed the mode: `merge`, the go-ahead. Plan, `Route: local (no UI)`, build, PR 61, ready. `READY https://github.com/acme/shop/pull/61` at `9e18c16`. `merge.sh acme/shop 61 --sha 9e18c16…` prints `MERGED https://github.com/acme/shop/pull/61 merge 4f2a1b0`. `prune-worktrees.sh` prints `removed ~/development/worktrees/acme/shop/fix-57-export-date-iso (96M), branch fix/57-export-date-iso deleted (-D)`. Report, with `Ship mode: merge (set) · none` above the `MERGED` line.

**User:** `/ship --merge #57` in a T3 thread on the main checkout.

As above, but at 5.3 the chat says `Plan: <path> · ship mode merge (set) · next: 5.4 Setup files`, and the thread moves; the turn ends. T3 starts the next turn in the new worktree, and the run goes on at 5.4. After the merge `prune-worktrees.sh` prints `kept <WT> (96M): this session is in it`, and the report has `Worktree stays: this thread is in it. The next /clean-worktrees from another chat removes it.`

**User:** `/ship https://github.com/acme/shop/issues/80`; the plan names a small text change and no risk.

Step 2 picks `merge`: `copy change in one file, no risk in the plan`. Typing `/ship` is the go-ahead. Build, PR 81, `READY`. Before the merge the agent reads `gh pr diff 81`: the build also changed a shared helper that six screens call. That is riskier than the plan said, and a pick can only move to the safer mode. No merge. Report: `Ship mode: ready (was merge) · the build changed a shared helper six screens call`, then `READY https://github.com/acme/shop/pull/81`. The merge is the user's.

**User:** `/ship https://github.com/acme/shop/issues/70 #71 #73`; the plan has no risk; the repo allows only squash. The agent picks `merge`.

`Route: local (no UI)`. One PR, 72 on `main`, with `Closes #71, closes #73`, and `READY`. Its diff matches the plan. `merge.sh` on 72 prints `MERGED … squash 7c1d2e3`, and GitHub closes #71 and #73. Prune. One report block.

**User:** `/ship --ready --here #44 on feat/42-teams --place 'bash place.sh 44'`, from a caller.

make-plan plans #44 with `Base: feat/42-teams`. build-and-prove ends `BUILT feat/44-invite-emails`. Step 6 runs `bash place.sh 44 <WT> feat/44-invite-emails` from the session's folder, and its last line is `MOVE feat/43-invite`. Ship takes the merge base of `HEAD` and `origin/feat/42-teams`, fetches `feat/43-invite`, rebases `--onto origin/feat/43-invite`, and runs build-and-prove's follow-up with `rebased on feat/43-invite` and `--base feat/43-invite`. It asks again and gets `BASE feat/43-invite`. make-pr opens the PR on `feat/43-invite`, and ready-pr readies it. Report: `Ship mode: ready (set) · none`.

**User:** `/ship --merge https://github.com/acme/shop/issues/42`; ready-pr ends `READY https://github.com/acme/shop/pull/43 (waiting for approval)`.

No merge: a person's approval is the user's. The report ends `NOT MERGED https://github.com/acme/shop/pull/43: waits for approval`. No prune.

**User:** `/ship https://github.com/acme/shop/issues/42 devin`.

`Route: cloud (devin, named)`. build-in-cloud § First prompt whole with Devin, a line-by-line watch on it. Later `finished` with PR 44; finish check passes; Ready step says `READY`. Report with `session: <url>`.

**User:** `/ship https://github.com/acme/shop/issues/88`; the plan says `Platform: windows`.

`proofbox has no Windows. Build it on Devin?` A yes, B stop. The user says A: `Route: cloud (devin, asked)`, as above.

**User:** `/make-plan https://github.com/acme/shop/issues/42`, then, once the page is open, `/ship`.

No issue named, no build yet, and the plan of #42 is in this chat: § No issue case 2. `Plan: ~/.agents/artifacts/plan/plan-acme-shop-42.md`, step 1 is skipped. Step 2 picks `ready`: the base copy is removed, and `Route: local (3 walks)`, then on as for any ticket.

**User:** after a long chat that settled a CSV export for orders, with no issue: `/ship the CSV export`.

No build, no plan: § No issue case 3. make-plan's chat form prints `Brief: [feat] Export orders as CSV · feat · size/M` with its Done-when lines, the gate passes, the plan is `plan-acme-shop-chat-export-orders-csv.md`, and step 2 picks `ready` with no wait. `Route: local (2 walks)`. Branch `feat/export-orders-csv`; the PR has no `Closes` line. Report.

**User:** `/ship devin` after the same chat.

Case 3 again, then Route: `A chat plan has no issue, so it cannot build in the cloud. Run /file-issue first.` Stop.

**User:** `/ship https://github.com/acme/shop/issues/61` where the issue has no Done-when list.

make-plan's gate fails: the question that closes it, `/grill` named. Stop. Nothing is built.

**User:** `/ship --ready https://github.com/acme/shop/issues/90`; the repo has no review tool.

No review tool. On an L PR, ready-pr's watch on PR 91 finds none, so ready-pr runs review-pr, which finds one `🟠 should`; validate-pr-reviews judges it `fix here` with the PR's threads, the fix is committed and pushed, nothing is posted. Then ready-pr: `READY https://github.com/acme/shop/pull/91`. The report's `Route:` line ends ` · review-pr: comment`. On a safe M PR with no review tool, ready-pr skips review-pr and the `Route:` line ends ` · review-pr: skipped (M)`.
