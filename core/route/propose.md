# Propose a step

How to read an issue no label routes, the Router's `"stage":"unlabeled"`, and guess the step its thread should run. A proposal starts nothing; the user's yes does, and the skill then writes the answer to the Label store as a label through the label writer, `answer-label.sh`. § Text does the same for a problem or an idea with no issue.

## Step

Read the issue, its body and comments. The first case that holds:

1. A person must do it outside the repo, per `../github/issue-rules.md` § Task body: `task`.
2. Something is broken or slow today, by the bug words in `../../skills/capture/SKILL.md` § Hard rules: `triage`.
3. Its work has parts that can ship on their own, each with its own goal: `cut`.
4. It passes `## Readiness gate` in `../github/issue-rules.md`: `ship`, then § Size.
5. An open PR closes it: `ready-pr`.
6. It is done, a duplicate, or out of date: `close`, with the proof: the PR, the issue, or the line that shows it.
7. An idea that is not decided yet: `grill`.
8. No case holds for sure: `unsure`, with the two best guesses and a reason for each.

## Text

A text is a problem or an idea with no issue, which run-in-t3 starts a thread for. Take the first case of § Step that holds for it, with three changes:

- Case 3, work with several parts, gives `grill`, as case 7 does.
- Cases 5 and 6 need an issue: skip them.
- The guess starts its thread at once, with no yes.

## Size

For `ship`, or `unsure` with `ship` as a guess: size the work from the code, never from the title. Find the code the issue touches, with an explorer per `../subagents/facts.md` when it is more than a few files, and guess the lines the change will add and remove, on the scale of `../sizing/size.md`. Hold the size and its estimate line, as `size.md` writes it: `S: about 20 lines, 2 files`. A `ship` also gets its Difficulty, per `../github/issue-rules.md` § Difficulty, from the facts the size read, with no lookup of its own. A ship may be any size, XXL too.
