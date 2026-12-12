---
name: build-and-prove
description: "Build a /make-plan plan on this machine and prove it: Coding runs on the local machine, then one proofbox Sandbox runs the Gates the PR's CI does not run and, for a plan with UI walks, the app, while a walker subagent films the walks like a test user. A plan with no UI starts that Sandbox only when such a Gate is left. Ends at a branch with one commit per slice and a proof folder for /make-pr. Also runs a follow-up on a branch it built, a change or review fixes, and redoes only what the change touches. /ship runs it by default. Use when a /make-plan plan from this chat is ready to build on this machine, or a branch it built needs a follow-up."
disable-model-invocation: true
---

Paths in this skill are relative to its real folder: the one that holds this `SKILL.md`, after links are followed, as `realpath` prints it. Before you run or read one of them, put that real folder's absolute path in front of it.

One plan, one branch, at most one proofbox Sandbox, one proof folder. Facts come from reading, per `../../core/subagents/facts.md`. Big forks go to the user; everything else you decide, write down, and go on. You never push and never open a PR: `/make-pr` does that with the proof folder.

Each shell command names its folder, since one shell call's folder may not carry to the next. Every git command in the worktree is `git -C "$WT" …`.

## Sandbox

Coding runs on the local machine: each slice's red and green test, typecheck, and lint, in the worktree, with the repo's packages installed there.

**No UI, a Sandbox only for the Gates.** A plan with `UI: none` starts a Sandbox only when a Gate the PR's CI does not run is left for it, and runs only those Gates there (ADR 0079). Steps 2, 4, and 6 run then, from step 8, per `references/checks.md`, and step 11 runs when they did. Its perf measure runs on the local machine. The rest of this section is for a plan with UI walks, except `box.sh up`, `gates`, and `down` and the Sandbox fault, which hold for any Sandbox.

One run of a plan with walks has one proofbox Sandbox. It starts after Coding and runs the Gates the PR's CI does not run, the app, the before shots, and the walks (ADR 0011 and ADR 0038 in this repo). A slice test that needs a tool the local machine lacks, or a slice's e2e spec files, start it early, and the run keeps it. `scripts/box.sh` holds the Sandbox; it prints its usage with no arguments.

- `box.sh up <proof-dir> <worktree> <linux|macos> <owner/repo>` creates it with an idle time of 30m on Linux and 10m on macOS, proofbox's default max life of 3h, and no `--provider`, so proofbox's own config picks the Provider. It shows every line proofbox prints as it makes the Sandbox, so a failed setup script's last lines come before the `stop:` line. It reads the setup script, the Secrets file `app.env`, which it passes as `--secrets`, and the optional size file from `~/.agents/proofbox/<owner>-<repo>/`. With a Sandbox already in `<proof-dir>`, it keeps that one and prints its id.
- `box.sh run <proof-dir> [--from <folder>] -- <command>…` uploads the worktree's changed files, or `<folder>`'s, runs the command, and exits with its code. A Sandbox that is gone, idle too long or past its max life, is made again once from its Snapshot, and `run` says so on stderr. Nothing is lost: the code lives in the worktree. A run can last longer than one Sandbox. It notes in `box.env` which tree the Sandbox holds: `BOX_TREE=base` after `--from`, else `BOX_TREE=branch`.
- `box.sh start <proof-dir> [--from <folder>] [--url <url>] -- '<Run line>'` uploads as `run` does and starts the app in its own process group, prints `TREE=base` or `TREE=branch` and `SANDBOX=<id>`, and with `--url` waits up to 120 s for it to answer (step 9a).
- `box.sh stop <proof-dir> [--url <url>]` ends the app's process group, waiting up to 30 s before it kills it, and with `--url` waits up to 30 s for the port to be free (step 9a).
- `box.sh open <proof-dir> -- '<command>'` and `box.sh close
  <proof-dir>` are the walker's: they start its browser or terminal in
  its own process group and end that group, waiting up to 10 s before the kill. Neither uploads or makes a gone Sandbox again.
- `box.sh fit <proof-dir> [<w>,<h>]` is the walker's check before each recording: on linux that the browser window ends above the taskbar, on macos that the window is as tall as the asked page plus the browser bars, and on both that it ends inside the screen's right edge: `FIT`, or `TALL`, `WIDE`, or both lines with exit 3. Like `open`, it neither uploads nor makes a gone Sandbox again.
- `box.sh gates <proof-dir> [--ci <worktree> <base>] [--on-local '<command>']… [--not-run '<command>' '<why>']… [--no-saved] -- '<command>'…` runs each command as `run` does, keeps each one's own exit code and full output in a temp file, and writes every line of `<proof-dir>/checks.txt` (step 8). `--ci` leaves to CI each Gate, after `--` or as `--on-local`, that the PR's CI runs, read from that worktree's workflows; the other `--on-local` Gates run on the local machine. It exits 3 on a red Gate, and 4 when a Gate is left for the Sandbox and none is up. It saves the `--on-local` and `--not-run` Gates in the proof folder and runs them again on each later call that names none; `--no-saved` drops the saved set.
- `box.sh perf <proof-dir> '<line>'` saves the perf line in the proof folder and writes it into `checks.txt`, in place of an older one. Each later `gates` call writes it again, with the SHA it was measured on (step 8).
- `box.sh down <proof-dir>` deletes it and prints `REMADE=<n>`, how many times it was made again. With no Sandbox started it prints `REMADE=0` and needs no proofbox.

`stop:` on stderr is the reason to stop. Every stop after `up` runs `down` first, so no Sandbox is left running; the worktree and its commits stay.

**Sandbox fault.** A command in the Sandbox that prints `not found` for a tool a setup script can install is the setup script's, not the code's, whatever its exit code: a script can catch the 127 and exit 1, as a check script that prints `stop: not inside a git repo` after `git: command not found` does. Check the tool with `box.sh run "$PROOF" -- sh -c 'command -v <tool>'`; exit 1 confirms it. A setup script from an earlier run, one that writes no `$PROOFBOX_ENV`, fails this way. Rewrite the script per step 4, `box.sh down`, `box.sh up` (step 6), and run the command again. This holds wherever the command ran: a slice test in a Sandbox Coding started early, a Gate, the app, a walk. After three in one run: `box.sh down`, then stop with the last one.

## Forms

- `/build-and-prove <plan.md>`: the plan of one ticket.
- `/build-and-prove <plan.md> --base <branch>`: the plan, its branch made from `<branch>` in place of its `Base:` line.
- `/build-and-prove <plan.md> [--base <branch>] follow-up
  <change>`: more work on the branch a build of this plan made
  (§ Follow-up). `/ship` uses it for a change, for review fixes, and after its place step moves the branch.
- No plan named and none in this chat: say `Run /make-plan first.` and stop.

## Todo list

Before step 1, open a todo list with your harness's tool, per `../../core/subagents/harness.md`, row Keep a todo list. No such tool: print the list in chat once, then one line as each item starts, as `5. Coding.` It holds one item per step of § Steps, its number and bold title word for word, as in `5. Coding.` Run by `/ship`, open no list of your own: ship's list already holds these steps under its step 5, so mark those items.

Mark each item in progress as it starts and done as it ends. A step the run does not do stays in the list as `<title> skip: <reason>`, as in `7. Before shots. skip: no Before steps`. After the chat is compacted, the list says where the run is: go on from the first item that is not done.

## Steps

1. **Plan.** Read the plan `.md` whole: step 5 pastes its blocks into the builder's prompt. Stop with one line on each of these:
   - no file at the path: `No plan at <path>.`
   - no `# Plan:` heading, or no `Repo:` line under `## Facts`: `<path> is not a /make-plan plan.`
   - a `## Stack` block: `<path> has a ## Stack block, a stack of PRs no skill builds now; plan the work again with /make-plan.`
   - `Platform: windows`: `proofbox has no Windows. Use Devin: /ship
     <issue-url> devin?` and wait for the answer. A chat plan (no
     `#<n>` in its `# Plan:` line) has no issue for Devin: `proofbox has no Windows, and the cloud needs an issue. Run /file-issue first.` and stop.

   Hold `REPO` (the `Repo:` line), `BASE` (`--base`, else the `Base:` line), the issue number `N`, `UI` (the `UI:` line), the OS (`linux`, or `macos` for `macos-outpost`), `PERF` (the plan's `Perf` block, or none), and `TICKETS` (the numbers on the plan's `Tickets:` line, or none). The slug is `<owner>-<repo>-<N>`. A chat plan (`../../core/plan/plan.md` § Chat plan) has no `N`: its slug is the plan file's, `plan-<slug>.md`. `PROOF` is `$HOME/.agents/artifacts/proof/<slug>`. Make it.

2. **proofbox.** `UI: none`: mark it `2. proofbox. skip: no UI; step 8 runs it if a Gate needs the Sandbox` and go to step 3. Else `command -v proofbox`. Missing: say `proofbox is not installed: https://github.com/linhvu0711/proofbox` and stop. Then its version and the login, before any work:

   ```bash
   bash scripts/box.sh auth <os>
   ```

   - `stop: log in first: <command>`: show the command, copy it with `../../core/copy.sh` (any other exit than 0: say `Clipboard copy skipped.`), and stop. Coding has not started.
   - `stop: proofbox is too old: run proofbox update`: show it, copy `proofbox update` the same way, and stop. Coding has not started.
   - Any other `stop:`: show it, stop.

3. **Worktree.** The branch follows a branch name the repo rules set, per `../../core/coding-standards/repo-rules.md`; else the PR shape § Branch (`../../core/github/pr-shape.md`): the issue's type, its number, two to four words, as in `fix/133-uninstall-reverses-setup`. A chat plan: the type from its title, then the words of its slug after `chat-`, as in `feat/export-orders-csv` for `acme-shop-chat-export-orders-csv`. The slug was picked so that no branch had this name, so an existing branch here is this plan's follow-up (§ Follow-up).

   ```bash
   bash ../../core/git/checkout.sh <REPO> <branch> --base <BASE>
   ```

   `stop:` on stderr: show it, stop. A `worktreeinclude:` line names the git-ignored files the repo's `.worktreeinclude` copied into the worktree, or skipped; show it and go on. Hold `WT` from the `WORKTREE=` line. The branch has commits ahead of `origin/<BASE>` already: this is a follow-up (§ Follow-up), with no change when none was named.

4. **Setup files.** `UI: none`: mark it `4. Setup files. skip: no UI; step 8 runs it if a Gate needs the Sandbox` and go to step 5. Else the folder is `~/.agents/proofbox/<owner>-<repo>/`, outside every repo, as proofbox wants (its ADR 0007).
   - No `setup-<os>.sh`: write it from what the repo shows: the runtime versions (`.nvmrc`, `.tool-versions`, `engines`, `packageManager`), the install command its lockfile calls for, the tools the plan's `Test`, `Lint`, `Build`, and `Run` lines need, and the tools the commands of its UI walks and videos use, and the browsers its e2e tests need. A plan with web walks gets Node, the repo's Playwright, and its Chromium (`npx playwright install chromium` with `PLAYWRIGHT_BROWSERS_PATH` under `/tmp/pb`), with Playwright on `NODE_PATH` when the repo has none, for the browser starter. The Sandbox image has no terminal window: a plan whose walks or videos type a command gets xterm, Debian 12's `xterm` and `libutempter0` packages fetched from deb.debian.org and unpacked with `dpkg-deb -x` into `/tmp/pb/xterm`, since the image has no root and no package lists, and a `/tmp/pb/bin/xterm` wrapper that sets `LD_LIBRARY_PATH` to the unpacked libraries. It runs once on proofbox's Base image, as a user with no sudo, before the work is built. `$HOME` is the Work folder, so the script keeps every tool, cache, and store outside it, in `/tmp/pb`. It puts them in reach of every later command by writing `NAME=value` lines to the file at `$PROOFBOX_ENV`, the Setup env: `PATH`, with its tool folders first (`echo "PATH=/tmp/pb/bin:$PATH" >> "$PROOFBOX_ENV"`), `LANG=C.UTF-8`, so a terminal's xterm draws `✔`, and any other setting its tools need. It writes no `env.sh`, and no command loads a file first. A name in `app.env` never goes in the Setup env: proofbox stops on it. Say `Setup: wrote <path>`.
   - The app needs settings (`.env.example`, the plan's `Run` line): no `app.env` yet, or one that lacks a name: write the names whose values the repo shows (a test port, a local URL), and an empty `NAME=` line for each secret. Then one message: the file's path and the names to fill in, never a value. Wait until the user says it is done. Never print the file.
   - `size`, optional, one line such as `8x16`: the Sandbox size for every run of this repo, which `box.sh` passes as `--size`, on `up` and on each remake. The skill never writes it; the user does, when proofbox's default (4x8 on Linux) is too slow.

5. **Coding.** Install the repo's packages in `$WT` on the local machine, with the install command its lockfile calls for (the one step 4 reads for the setup script); a repo with no lockfile installs nothing. The install fails because the local machine lacks its tool (`command not found`, exit 127): say `<tool> is not installed on this machine; install it and run again.` and stop. Coding has not started, and no Sandbox runs. With `UI: none` no Sandbox runs in Coding. Else no Sandbox runs yet: `proofbox list` shows none of this run until the last slice is committed, unless a slice test needed a tool the local machine lacks, or a slice ran its e2e spec files (§ Sandbox).

   Assemble the prompt per `bash ../../core/handoff/render.sh local prompt`: the head lines with `Branch`, `Worktree`, and `Proof folder` (`PROOF`), the issue's `Task` and `Done when` verbatim, and for `TICKETS` each ticket's, per the prompt rules § Several tickets (a chat plan: its `## Brief` block's), the plan's blocks, and the rules block from `render.sh local rules` pasted whole, unchanged, once. No `UI walks`, no `Videos`. On a follow-up, one line under `# Slices` first: `Slices 1 to <k> are committed; start at slice <k+1>.` (§ Follow-up). Check: every Proof row, every `file:line`, zero placeholders. Write it to `$HOME/.agents/artifacts/plan/prompt-<slug>.md`. Say `Prompt: <path> (<n> lines)`.

   You build. Read the prompt file and follow it whole as its builder, in `$WT`: slices in order, tests first, each slice's test, typecheck, and lint on the local machine, in `$WT`, and its e2e spec files in the Sandbox, one commit per slice. A slice test in the Sandbox that stops on a tool `not found` is a Sandbox fault (§ Sandbox): fix it and run the test again. With `UI: none`, Coding starts no Sandbox, as the prompt's rules say: the e2e spec files are left to the PR's CI, and a slice test whose tool the local machine lacks stops and asks the user to install it. Say `Build: slice <k> of <n>` as each slice is committed. Its § Surprises are yours: stop and ask the user where it says stop and ask. It ends at `BUILT <branch>`.

6. **Sandbox up.** `UI: none`: mark it `6. Sandbox up. skip: no UI; step 8 runs it if a Gate needs the Sandbox` and go to step 7. Else after Coding:

   ```bash
   bash scripts/box.sh up "$PROOF" "$WT" <os> <REPO>
   ```

   - `stop: log in first: <command>`: the login expired since step 2. Show the command, copy it with `../../core/copy.sh` (any other exit than 0: say `Clipboard copy skipped.`), and stop.
   - A line that says the setup script failed: proofbox printed its last 50 lines above it. Fix the script and run `up` again; after three tries, stop with the last line.
   - Any other `stop:`: show it, stop.

   When Coding started one for a missing tool, `up` keeps it and prints the same id. Say `Sandbox: <id>`.

7. **Before shots.** Only when `UI` is not `none` and a walk's `Before` line names steps, and only for a walk with no `before-<walk>.png` in `PROOF` yet. It runs after Coding, and again from `references/walks.md` § 9c. Sort, before a round films, for the before shots a Wrong walk fix deleted. Such a run numbers its walker rounds on from the last `walk-report-before-<r>.md` in `PROOF`, so no earlier report is overwritten. Read `references/walks.md` whole first: this step uses its three sections, 9a to 9c, which are the whole file. The Sandbox must hold the base, since Coding has committed: `bash ../../core/git/base-tree.sh "$WT" <BASE>`, which fetches `origin/<BASE>` just before and adds a detached worktree of it, never the local branch of the same name, which can lag. `stop:` on stderr: show it, stop. Hold its `BASE_TREE`. Every start of the app in this step, the first and each one again below, is `box.sh start "$PROOF" --from <BASE_TREE> …` (step 9a), so the base is what runs; each prints `TREE=base`, and a `TREE=branch` is a start without `--from`: stop the app and start it again with it. Start the app, send the walker in `before` mode and round 1 (step 9b), and stop the app (step 9a, Stop the app) unless the walker ended with `GONE <id>`. On `GONE`, start the app again from `BASE_TREE` and send the walker once more, round 2, as step 9c says. Each `FAIL` line in the `BEFORE` report is sorted by step 9c, and its `before-<walk>.png` is deleted, so no failed shot stays in `PROOF`:
   - A Sandbox fault: fix the setup script, `box.sh down`, and start again from step 6.
   - A `page taller than the screen` or `page wider than the screen` `FAIL`: a Wrong walk fixed with the page size, not the `Before` line. Give the size that `references/walks.md` § 9c. Sort, Wrong walk, names for the Sandbox's OS to the line whose command opened the page: the `Before` line when it starts with a backticked command that opens it, else the walk's `Setup`, or the `Open` line when the walk opens no page of its own. Add a `Decided` line, and go on as for any other `FAIL`.
   - Any other `FAIL`: the `Before` line's steps do not reach the screen it names on the base, a Wrong walk. Fix the line in the plan `.md`, add a `Decided` line, start the app again from `BASE_TREE` (step 9a), send the walker again for each walk with no `before-<walk>.png`, and stop the app (step 9a). A second `FAIL` for it: `box.sh down`, then stop with that line.

   Remove it, `bash ../../core/git/base-tree.sh --remove <BASE_TREE>`, only when this step ends, with the shots or with a stop. The next `start`, `run`, or `gates` without `--from` puts the branch back, and `box.env` notes it. Say `Before shots: <n>`.

8. **Gates.** `UI: none`: read `references/checks.md` whole first: it says when its Sandbox starts and where its perf measure runs. The `gates` call below is the same for every plan.

   Yourself, once, on the head commit: the full suite, typecheck, lint, and build under `Facts`, every command the repo's `AGENTS.md` or `CLAUDE.md` names as a check, and every command a row of the plan's Proof table names as its proof, as `mycli status`, but not a `Perf:` command, all in one call, a command named twice once, each command in single quotes, a `none` line left out:

   ```bash
   bash scripts/box.sh gates "$PROOF" --ci "$WT" origin/<BASE> -- '<Test>' '<Typecheck>' '<Lint>' '<Build>' '<check>'
   ```

   It asks `../../core/github/ci-covers.sh` which Gates the PR's CI runs (ADR 0038), reading a `paths` or `paths-ignore` filter under `pull_request` against the files the branch changes since `origin/<BASE>`. Each of those runs on the PR, not here, and its line is `<command> · <short SHA> · not run: CI runs it (<workflow file>)`. It runs each other Gate in the Sandbox and writes `$PROOF/checks.txt` fresh, one line per command and the saved perf line last: the command, the short SHA, the last line of its output, and where it ran, as in `pnpm test · 1a2b3c4 · 116 pass, 0 fail (sandbox)`. A repo with no CI runs every Gate in the Sandbox. A Build that CI runs leaves no build output in the Sandbox, so the plan's `Run` line builds what the app needs, as `pnpm build && pnpm preview` does; the before shots and a Sandbox made again start with no build output too. Write no Gate line by hand. `/make-pr` counts these lines and runs none of them again. Exit 3 means a red Gate: stderr has `red: <command> · exit <code> · output <file>` for each. A red Gate is the builder's: a follow-up per `render.sh local prompt` § Follow-up, `# Check` naming the Gate and its output file, so the builder reads the output and does not run the Gate again. Then the `gates` call again, which writes the file fresh. Exit 4 means a Gate is left for the Sandbox and none is up: `box.sh up` (step 6; a plan with no UI: steps 2, 4, and 6, per `references/checks.md`), then the `gates` call again. Exit 1 is a stop, with `stop:` on stderr: show it, `box.sh down`, stop.

   A Gate that prints `not found` gets a `missing tool:` line on stderr. It sorts in this order. First, a tool no setup script can make work in the Sandbox, such as `docker`, which needs a daemon and root: the Gate runs on the local machine, below. Any other tool, such as one the `Test`, `Lint`, or `Build` line names, is a Sandbox fault (§ Sandbox), whatever its exit code: fix it, then the Gates again.

   A Gate the Sandbox cannot run in any case, such as `pnpm test:docker` with no Docker in the Sandbox (`docker: command not found`, or its output names a service the Sandbox lacks): run `gates` again with it as `--on-local '<command>'` in place of its place after `--`. `box.sh` runs it on the local machine in the worktree, and its line ends `(local machine)`; with `--ci`, one the PR's CI runs is left to CI, as any Gate is. A Gate that can run in neither place goes in as `--not-run '<command>' '<why>'`, and its line is `<command> ·
   <short SHA> · not run: <why>`. `gates` saves both kinds in `PROOF` and runs them again on each later call that names none, in place of the same command after `--`; a call that names one replaces the saved set. A saved Gate that can run as normal again, as when Docker is back: `--no-saved`, with the special Gates that still hold.

   A plan with walks and a `PERF` block: after the Gates, measure per `../../core/perf/benchmark.md`. Add the base tree, `bash ../../core/git/base-tree.sh "$WT" <BASE>`, as step 7 does. Run the block's `Command` in turns, `box.sh run "$PROOF" --from
   <BASE_TREE> -- <Command>` then
   `box.sh run "$PROOF" -- <Command>`, as many times each as the `Pass rule` says. Save one line with `bash scripts/box.sh perf "$PROOF" '<line>'`, the line `<Command> · <short SHA> · <metric>: <base median> → <head median> <unit>, median of <n> in turns, spread <low> to <high> (sandbox)`. A base median outside the `Before` spread adds ` (issue Baseline: <Before>)` before `(sandbox)`, per `../../core/github/pr-shape.md` § Proof. A head that misses the `Pass rule` is a red Gate: a follow-up, as above. Remove it, `bash ../../core/git/base-tree.sh --remove
   <BASE_TREE>`.

9. **Walks.** `UI: none`: no walker; say `Walks: none (no UI)` and go to step 10. Else read `references/walks.md` whole and follow it, since each round runs all three of its sections: rounds, at most three, each 9a start the app, 9b walker and video check, 9c sort.

10. **Proof folder.** A plan with walks: write `$PROOF/demo.md`, the `## Demo` part per `../../core/github/pr-shape.md` § Demo, each image and video as `./<file>` in `PROOF`, each video's line with its commit from `videos.txt`. A plan with no walks has no `demo.md`. Then write `$PROOF/proof.md`: the `## Proof` part per `../../core/github/pr-shape.md` § Proof, one row per Done-when line from the plan's Proof table, the test case by name, and for a plan with walks the `Seen in` column. A row proved by a command carries the command, the short SHA, and the result from `checks.txt`. The Target line's row of a plan with a `PERF` block carries the perf line from `checks.txt`, per `../../core/github/pr-shape.md` § Proof. A `not run` line from `checks.txt`, `not run: CI runs it` too, goes in as its command, `not run: <why>`, and the words `CI must prove it`.

11. **Down.** `bash scripts/box.sh down "$PROOF"`. Hold its `REMADE` count for the report.

12. **Report.** Chat gets this and nothing more:

    ```
    Built: #42 Export orders as CSV · feat/42-export-orders-csv · 4 commits
    Checks: pnpm lint, pnpm build green on 1a2b3c4 in the Sandbox · pnpm test: CI
    Walks: 3 passed in round 2 · videos: 2 · built by: session
    Walk notes:
    - after round 1 · walk 2: FAIL · step 3: no `Save` button; the screen shows `Save changes` · fail-2.png · video 1 @ step 3
    - W2 See changed after round 1: "Saved" → "Changes saved". The toast text is the app's
    Sandbox: made again 1 time
    Proof: ~/.agents/artifacts/proof/acme-shop-42
    BUILT feat/42-export-orders-csv
    ```

    The `Walk notes:` block copies, word for word: each `FAIL` line of every `walk-report-before-<r>.md` and `walk-report-after-<r>.md` in `PROOF`, with its mode and round in front; and each `Decided` line this run added in the `W<w> ... changed after round <r>` shape (`references/walks.md` § 9c. Sort). None of them: no notes block, and the `Walks:` line says the walks passed, as above.

    The `Checks:` line names each Gate once: the green ones with where they ran, then the ones left to CI, as in `Checks: pnpm lint green on 1a2b3c4 on the local machine · pnpm test: CI`. `UI: none`: `Walks: none (no UI)`. `REMADE=0`: no `Sandbox:` line. A chat plan: the first line has no `#<n>`, as in `Built: [feat] Export orders as CSV · feat/export-orders-csv`. The worktree is `WT`, and the branch is not pushed: `/make-pr` with the proof folder is next.

## Follow-up

More work on the branch a build of this plan made. The change is named any way: the user's words, as `the button says Export CSV`, or `review fixes are committed` when the fixes are already in commits. A rerun after a stop is a follow-up with no change, and so is the plain form on a branch with commits ahead of `origin/<BASE>` (step 3).

It runs steps 1 to 12 with the rules below. What is done is read from disk: the commits ahead of `origin/<BASE>`, the before shots in `PROOF`, `videos.txt` with each video's commit, and `checks.txt`. It writes the branch's commits and `PROOF`, nothing else: `/make-pr` updates the PR from `PROOF`.

- **The change.** Sort it first as `../make-plan/SKILL.md` step 5 sorts a fork; a big fork goes to the user, and the follow-up waits. A change that adds or changes a Proof row, a slice, a walk, or a video goes into the plan `.md` first, with a `Decided` line that says so, as a Wrong walk fix does (`references/walks.md` § 9c. Sort).
- **Step 2.** With slices or a change to build, as written, so a missing login stops before Coding. With nothing to build, the login check runs just before the first `up`, and not at all when no `up` runs.
- **Step 3.** `checkout.sh` hands back the same worktree, only when it is clean: a slice or a fix cut off before its commit leaves changes, and step 3 stops on them with the files named. The user commits or drops them, then runs again.
- **Step 5.** The commits ahead of `origin/<BASE>` are the first slices, one commit each, in order: `git -C "$WT" rev-list --count origin/<BASE>..HEAD` is the number done, and the prompt starts at the next one. A count at or past the number of slices means every slice is in. The change comes after the last slice, as one more part shaped by `render.sh local prompt` § Follow-up, with its own commits, so the count holds on the next follow-up. No slice left and nothing to build, as with `review fixes are committed` or `rebased on <BASE>`: no builder.
- **Sandbox.** `box.sh up` (step 6) runs at the first step that needs the Sandbox, and only then: a slice test that runs there, as step 5 says (a tool the local machine lacks, the slice's e2e spec files), a before shot to take, a Gate or the perf measure that runs there, a video to film. None of them: no `up`.
- **Step 7.** Only the walks with no `before-<walk>.png` in `PROOF`.
- **Step 8.** Every Gate step 8 names, from the plan as it is now, has a line in `checks.txt` that names HEAD's short SHA, and none is red: the Gates stand, and no `gates` call runs. The perf line is not a Gate line: it keeps the SHA it was measured on. Else step 8 as written; `gates` runs the build's saved `--on-local` and `--not-run` Gates again. Its call leaves CI's Gates to CI and needs no Sandbox when none is left. With a `PERF` block, the measure runs again only when `git -C "$WT" diff --name-only <its line's SHA> HEAD` names a file its `Command` runs, and `box.sh perf` saves the new line. A proof folder from a build before `box.sh perf` holds its perf line only in `checks.txt`: save that line with `box.sh perf` before the `gates` call, since `gates` writes the file fresh.
- **Step 9.** Films only the videos `references/walks.md` § 9c. Sort names; every other video keeps its files and its passes. None: no walker.
- **Steps 10 to 12.** As written: `demo.md` and `proof.md` again from `checks.txt` and `videos.txt`, `box.sh down`, and the report.
- **Todo list.** Run by `/ship` after its step 5 is done, open no list: say one line as each step starts, as `Follow-up: 8. Gates.`

## Examples

Sample runs, a login stop, and a wrong walk: `references/examples.md`. Read it when a step here is unclear.
