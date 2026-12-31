# Agents

## Rules

Read CODING_STANDARDS.md before you write or review code.

## Archived skills

To archive a skill, put its folder in `~/.agents/archived-skills/<skill>/`, never in a repo. Write an `ARCHIVED.md` in it with three lines: `Archived: <date>`, `Why: <reason>`, `From: <where it was, with the commit for a skill in this repo>`. If the name is taken, add `-2`. For a skill in this repo, copy its tracked files there; its delete from the repo goes in a PR. Claude Code, Codex, and Antigravity each see the archive through a link, `archived-skills`, in their own folder, so a new archive needs no new link.

## Checks

- `bash scripts/check.sh` checks the whole repo for leaks, paths that point to no file, and broken skills, agents, hooks, and notices. It names the file of each problem. The comment at the top of the script holds every rule and limit but one: how a hook line looks is at the top of `scripts/hook-lines.sh`.
- Turn on the git hooks once per clone: `git config core.hooksPath scripts/git-hooks`.
- The pre-commit hook runs `scripts/check.sh --staged`: leaks, paths, and harness words on the lines the commit adds, and every other check on the whole index.
- The commit-msg hook runs `scripts/check.sh --commit-msg`. It stops a subject over 50 characters, and a change to a skill, or to a shared file the skill reads, without that skill's `README.md`. When the README is still true, put the line `Readme: unchanged` in the message.
- `git commit --no-verify` skips both hooks. The Repo check on GitHub still runs `scripts/check.sh` and `tests/run.sh` on every pull request and every push to `main`; it does not check commit messages.
- `scripts/adopt.sh <name>` moves a skill from `~/.agents/skills` into `skills/<name>/`, links it back, and checks it. Run it from the main checkout, so the link points there.
- The post-commit, post-checkout, post-merge, and post-rewrite hooks run `scripts/link.sh`, which puts the skills, agents, hooks, and `rules/` into each harness. A new or renamed one needs no step by hand. Edit them here, never the copies in a harness's folder. In a worktree it does nothing. The comment at the top of the script lists every file it writes or removes, and the `--status` lines that sync-harnesses reads.
- A skill for this repo alone sits in `.agents/skills/<name>/`. `scripts/check.sh` reads it as it reads `skills/<name>/`; `scripts/link.sh` does not link it. `.claude/skills` is a link to that folder.
