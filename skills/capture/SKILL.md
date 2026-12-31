---
name: capture
description: "Capture a raw idea or a noticed bug as a lightweight GitHub issue so it is not lost, without diagnosing, planning, or typing it. The issue is a seed (an idea that may grow into work or be dropped) or a bug (a thing seen broken, not yet defined as a fix). Works in any repo. Priority (p0 to p3) is optional: when the user gives one it becomes a label, otherwise none. Use when the user types /capture followed by the thing, or says things like 'capture this', 'park this', 'seed this', 'log this bug', 'track this for later', 'note this as an issue', 'just log it, no plan'. Do NOT trigger for 'create an issue', 'write a fix ticket', 'open a feature request', or any request that wants a proper, triaged issue with a real type; those go through /file-issue."
---

Paths in this skill are relative to its real folder: the one that holds this `SKILL.md`, after links are followed, as `realpath` prints it. Before you run or read one of them, put that real folder's absolute path in front of it.

# capture

Write one small GitHub issue that holds a raw thing. Two kinds:

- a **seed**: an idea. A feature, a refactor, a cleanup, anything that could be done. Nobody has decided to do it. It may be dropped.
- a **bug**: a thing seen broken. Behaviour that is wrong today. Nobody has decided how it must behave after a fix; that is what `/file-issue` writes when it turns the bug into a `fix` ticket.

The point is speed and low noise. File it and get out.

## Hard rules

- **Seed or bug, nothing else.** The nine real types (`../../core/github/issue-rules.md` § Types), `improve`, and every other word mean "decided". A seed and a bug are not decided. The label holds the kind; the title shows the word step 3 gives, which a repo's written rule can make another one.
- **The kind comes from the words.** It is a bug when the text says something behaves wrong today: `bug:`, "broken", "wrong", "crashes", "fails", "shows X but should Y", a stack trace, a review finding that is true. Anything else is a seed. Not sure: seed.
- **No diagnosis. No plan.** Do not root-cause, estimate, propose an approach, or write acceptance criteria. A cause the chat already proved by running something is a fact for Context; a cause it only suspects goes on one `Open:` line.
- **No digging.** Use only what is already in the conversation: no code reads, no searches. The commit lookup, the GitHub check, and the upload of § Written for a stranger, and the title facts of step 3, are not digging; run them.
- **Written for a stranger.** Follow `../../core/github/issue-rules.md` § Written for a stranger.
- **One question at most:** "Which repo?", when it cannot be determined.
- **Labels:** `seed` or `bug`, plus `p<N>` only when the user gave a priority. Never any other label.
- **No assignee** unless the user names someone, per `../../core/github/issue-rules.md` § Assignee. No milestone, no project board.
- **Never edit or close existing issues.**

## Steps

### 1. Find the repo

A repo the chat names for this issue, as a caller skill names one: use it. Else:

```bash
gh repo view --json nameWithOwner -q .nameWithOwner
```

It fails: use the repo the conversation is clearly about. Still unknown: ask the user which `owner/repo`. `gh` not authenticated: stop and tell the user to run `gh auth login`.

### 2. Get the priority (optional)

Map the user's words to one level by the table in `../../core/github/issue-rules.md` § Labels. "whenever" is p3 too. No such word: no priority label, no question, no guess.

### 3. Get the title shape

Per `../../core/github/titles.md`, for an `issue`, with the word `seed` or `bug`. Done when you know the shape and if the word shows in it.

### 4. Quick duplicate check

One search, 2 or 3 keywords from the idea:

```bash
gh issue list --repo owner/repo --state open --search "<keywords>" --limit 10 --json number,title,url
```

A result that is clearly the same thing: show it to the user and stop. Otherwise run the closed search of `../../core/github/issue-rules.md` § Duplicates and seeds, on the same keywords. A clear closed match does not stop it: it goes in the body's Context as one `Related: #<n> (closed)` line.

### 5. Write the title and body

The title says the thing in a short noun phrase, in the shape of step 3: `[bug] Nightly job skips rows with null email`, or `Nightly job: rows with null email are skipped` in a repo that writes `Area: what you see`. The priority goes in the label, not the title.

Write the body to a temp file, `$f` below. Keep it short. A seed has three sections, a bug four. A seed:

```markdown
## Seed
One to three sentences in the user's own words. What the thing is.

## Context
Only facts already in the conversation: code as permalinks, an error
verbatim in a code block, the few log lines that matter, a PR or issue
ref, the environment when it matters. One `Related: #<n> (closed)` line
per closed match from step 4. One `Open:` line for a suspected cause. One
`Found while …, YYYY-MM-DD.` line. Drop this section if there is nothing
concrete.

## Status
Seed only. Not triaged, not planned. May be dropped.
```

A bug:

```markdown
## Bug
Seen: one to three sentences in the user's own words. What happens.
Expected: one sentence. What should happen instead, when the user said
it; drop the line when they did not.

## Repro
Environment: version or commit, OS, provider; drop the line when the
behaviour does not depend on it.
Commands a stranger can paste, in order, from what the chat actually ran.
Then what they see when it fails, the error verbatim. The time it took
and how often it fails, such as `2 of 6 runs`, only when the chat
measured them; a failure seen once is `Seen once.`

## Context
Same as a seed.

## Status
Bug only. Not triaged, not planned. Becomes a `fix` ticket through
/file-issue once the behaviour after the fix is written.
```

The Repro comes only from what the chat ran or saw. Never invent a command or a result. When the chat holds no repro, the section is one line: `Not known yet.` A screenshot the chat already has goes into `## Bug` or `## Repro` as `![alt](./file.png)` and is uploaded in step 6.

Detail the user gave beyond this stays in `## Seed` or `## Bug` as plain prose, as they said it.

Before step 6, read the body once as the stranger. Fix each local path (`/tmp/`, `/private/`, a home folder, a scratch folder, a shell variable like `$S`), each ID of something that died with the session, each word only this chat explains, and each bare `path:line` in Context.

### 6. Create the issue

```bash
gh issue create --repo owner/repo --title "<title>" --body-file "$f"
# Add --assignee <login> only when the user named someone.
```

When the body references a screenshot or recording, first check that this `gh` can upload it: `gh issue create --help` lists `--attach`. It does: run the create from the folder that holds the files and add one `--attach './file.png#<alt text>'` per file; `gh` uploads each and swaps the `./file.png` reference for its URL. Then check that no `(./` reference is left in the issue body. It does not: replace each reference with one sentence of what the file showed, file the issue without the flag, and add `Screenshot not attached: this gh has no --attach.` to the report line.

If `gh issue create` fails, show the error and stop.

`gh` prints the issue's URL. Then write its labels to the Label store, per `../../core/github/issue-rules.md` § Labels, which also says what to do when that write fails.

### 7. Report

Copy the URL to the clipboard, then say one line:

```bash
printf "%s" "<url>" | bash ../../core/copy.sh
```

> Captured: <url> (on your clipboard)

Any other exit than 0: `Captured: <url> (clipboard copy skipped)`.

Nothing else, except the `Screenshot not attached` note from step 6 when it applies.

## Examples

Sample runs of each case: `references/examples.md`. Read it when a step here is unclear.
