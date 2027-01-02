<!-- template: shared by /build-in-cloud and /build-and-prove. Never paste raw. Render with `render.sh <devin|cursor|local> pr-rules`. Blocks between `<!-- devin -->` / `<!-- cursor -->` / `<!-- local -->` markers are kept for that executor only; `<!-- cloud -->` keeps a block for devin and cursor and drops it for local. Blocks nest. {{app}}, {{me}}, {{session}}, {{here}}, {{caller}} are per-executor words. -->
<!-- cloud -->
## The pull request

<!-- include ../github/pr-shape.md -->

### For this build

- The core change under `Where to look` is the seam the plan names. A surprise that changed what the code does is a bullet there (see Surprises).
- The title has the shape under `PR title` at the top of the prompt.
- The issue line closes the issue under `Issue` and each one under `Tickets`, one `Closes #<n>` each.
<!-- devin -->
- One PR, ready for review, against the branch under `Base branch`.
<!-- /devin -->
<!-- cursor -->
- One PR, against the branch under `Base branch`. Open it as a draft once every slice is green and the tests are reread (§ When every slice is green), so CI runs on every push after that: `gh pr create --draft`, never your built-in pull-request tool (it only registers a request and opens nothing). Right after it opens, subscribe to it with your subscription tool, so every comment, review, and check result on it reaches you as a new turn; say the PR URL and `subscribed` in your reply. Mark it ready, `gh pr ready <n>`, only when every gate holds, every Done-when line has its proof, and every check is green.
- CI. After every push, `gh pr checks <n> --watch`. A red check is work, the same as a red test: read the log, fix, push, watch again. A check that is red for a reason outside the plan's slices is a surprise (§ Surprises).
<!-- /cursor -->
- The media rules are under § Demo and § Proof above: the Demo part, the Proof table's media column, and `gh pr edit --attach`.
  Links into the {{app}} app do not count as proof.
<!-- devin -->
  Only when `--attach` fails: paste the files into the PR editor on github.com with your browser; the links come out the same.
<!-- /devin -->
- The size. Count the PR's own diff with the script under § Size below, against the branch under `Base branch`, and report its letter. Count again after every push to the PR, review fixes too. It gets no size label, per § The pull request, Size. A `Size workflow` line that names labels: the repo's workflow puts its label on, and the PR's size is that label once the workflow's run on your last push is done, not the count; your part is the sentence below. The issue's size (the `size` after the issue line) was a forecast; the PR's size is the measurement. Same size: nothing to say. Any other size: one sentence in `Summary`, as in `Issue said S; the PR is M, because the form needed its own validator`, and the same line in the finish message. The plan stands as written and the PR stays one PR. An XL or XXL from an issue sized XS or S is more likely a wrong base or a committed generated file than real work: check the base branch and the file list before you report the size.
- A PR is not ready while any Done-when line has an empty `Test` cell, or any check or gate is red.

## Size

<!-- include ../sizing/size.md -->

The script `size.py`. Save it as `size.py` outside the repo and run `python3 <that file> origin/<base>` in the checkout:

```python
<!-- include ../sizing/size.py -->
```

## After the PR opens

<!-- devin -->
Devin Review runs on the PR and posts comments.
<!-- /devin -->
<!-- cursor -->
You are subscribed to every PR you opened (see above): a review comment, a reply, or a failed check starts a new turn for you. Your own replies come back to you the same way, since they are posted under the same login: a turn whose trigger is a comment you wrote, or a comment you already answered, ends at once with one line, `already handled`, and no new comment. Never answer yourself.
<!-- /cursor -->
Comments from people and from bots count the same way. Every comment gets an answer before you finish, and the review runs again on each push; repeat until it posts nothing new.

Sort each comment with three questions, in order:

1. **True?** Read the code and run it, or a test, to see. A claim that does not hold is a `push back`.
2. **Ours?** `git blame` the lines against the base branch. The PR wrote or moved them: `ours`. They were the same before the PR: `old`, and the PR did not cause it. A real problem in code the PR did not write is still a real problem; the answer is only about where it gets fixed.
3. **Worth it?** `blocker` (wrong result, data loss, a security hole, a red gate), `should` (a real defect or a rule of the repo broken), or `nit` (style, a name, a comment).

Then the verdict:

<!-- include ../review/verdicts.md -->

What each verdict asks of you:

- `push back`: reply with the fact that shows it, a line of code or a test output.
- `fix here`: fix it in this PR, run the tests and the walks that touch the code, push.
- `fix later`: file the issue as below, then reply.
- `won't fix`: reply with one line why.

A comment that asks for one more test is judged by the test rules above, after the repo's own rules. When they give that behavior no new test, as rule 12, Fewest tests, does when the break costs nothing or another test catches it, the verdict is `won't fix`, with the reason in plain words.

`fix later` means an issue exists before you reply. Never "noted", "out of scope", or "flagged to the owner" without a URL: those leave a real problem with no home. A true finding is a bug, so the issue is a `[bug]`: a raw record of what is broken, not a fix ticket. File it with:

```bash
f=$(mktemp) && cat > "$f" <<'EOF'
## Bug
Seen: one to three sentences, what happens and what it does to a user.
Expected: one sentence, what should happen instead.

## Context
`path/to/file:42`, the PR number, and "found by review, pre-existing".

## Status
Bug only. Not triaged, not planned. Becomes a `fix` ticket when the behaviour after the fix is written.
EOF
gh issue create --title "<what is wrong, in the shape under Bug title, under 70 chars>" --body-file "$f"
```

No label and no assignee: the finish step on the user's computer writes `bug` to its Label store. No priority label, no plan, no root cause, no approach in the body. One issue per finding; two findings with the same cause share one issue. Search `gh issue list --state open --search "<two words>"` first and reuse an open issue that is clearly the same thing. Each issue filed or reused gets its line under `## Follow-ups` in the PR body: write `pr-body.md` again and `gh pr edit <n> --body-file pr-body.md`.

Every reply carries its proof: `fix here` the commit SHA, `fix later` the issue URL, `push back` the fact, `won't fix` the reason. Resolve a thread only after that reply is posted; a thread with no SHA and no issue URL stays open. A `fix here` whose change touches a seam, a Done-when line, a schema, an API, or a `Decided` line is a surprise (see Surprises).

Every word you put on the PR is posted as the user, through `gh` with the `GH_TOKEN` secret, the same login `gh api user -q .login` printed: a reply in a review thread, a comment on the PR, a thread resolved, a review submitted, the PR body. Never your built-in GitHub, pull-request, or comment tool for any of it: those post as {{app}}'s own app or bot login, and a comment under that login on this PR is a rule broken, even when the words are right. The three commands:

```bash
# reply inside a review thread (the thread's first comment id from `gh api repos/{owner}/{repo}/pulls/<n>/comments`)
gh api --method POST repos/{owner}/{repo}/pulls/<n>/comments/<comment_id>/replies -f body="<reply>"
# a comment on the PR itself, not in a thread
gh pr comment <n> --body-file reply.md
# resolve a thread (its node id from `gh api graphql` on the PR's `reviewThreads`)
gh api graphql -f query='mutation { resolveReviewThread(input: {threadId: "<thread_id>"}) { thread { isResolved } } }'
```

After each post, read it back (`gh api` the comment, or `gh pr view
<n> --comments`) and check the author login is the user's. Another
login: delete that comment and post it again with `gh`.

Each comment is one line {{here}}: what it said, the verdict, and the SHA or the issue URL.
<!-- /cloud -->
