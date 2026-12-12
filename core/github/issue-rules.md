# Issue rules

Shared by `file-issue` and `file-epic`; `capture` follows § Written for a stranger and the label names. One issue here is a **ticket**: a unit of work an agent can pick up cold, in a fresh context window, and ship as one PR. The one exception is a `task`: work a person does cold in a platform outside the repo, and reports back. Everything below serves those two readers.

## Vocabulary

Titles and bodies use the repo's own words. The glossary is `CONTEXT.md` (or the `CONTEXT.md` of the bounded context named in `CONTEXT-MAP.md`). Decisions already made live in `docs/adr/`; an active ADR is a default, per `../adr/adrs.md` § Deciding: a ticket in that area follows it and names it in Context, or carries the overturn the user chose. When neither file exists, use the names the code uses. A decision made but not built yet waits in an open issue's `## Docs to write` (see Body): it is decided, not built, and counts as an active ADR.

## Written for a stranger

Every issue these skills write, a ticket, a `task`, or a raw seed or bug from `capture`, is read by someone with no access to the chat that wrote it or the machine it ran on, maybe months later: another person, or an agent in a fresh session. Write so that reader can act on the issue alone.

- **Nothing local.** No path on the writer's machine (a temp, scratch, or home folder), and no name of a thing that dies with the session: a VM or sandbox ID, a PID, a temp branch, a local port. Say what the thing was instead: "a fresh macOS VM", not its ID.
- **Nothing of the source repo.** An issue or comment filed in a repo other than the one the chat ran in names nothing of that repo: not its name, its `owner/name`, a path in it, or a path in one of its worktrees. In a quote, put what the thing is in its place, as "a web app's cart file". A caller that names the words to leave out, as audit-agent-sessions does, has each one checked before the issue is made.
- **No session words.** "Run 3", "the agent", "my limit", "as we saw above" mean nothing to the reader. Name what happened. How it was found is one line at most: `Found while <doing what>, YYYY-MM-DD.`
- **Code by permalink.** In Context, a file and line is `https://github.com/<owner>/<repo>/blob/<sha>/<path>#L<a>-L<b>`, where `<sha>` is the full commit the lines were seen at, read in the checkout where they were seen (`git -C <that checkout> rev-parse HEAD`), which is not always the current folder. It must be on GitHub in the issue's repo: `gh api repos/<owner>/<repo>/commits/<sha> --silent` succeeds. No such checkout, or GitHub does not have the commit: write the path with no line, because a bare line number drifts with the next change. Steps keep the short `path:line` form; the Files line in Context carries the permalinks for the same places.
- **Evidence in the issue.** An error goes in a code block, verbatim. A log goes in as the lines that matter, ten at most. A screenshot or recording the chat already has is uploaded with `--attach` on `gh issue create` or `gh issue edit` and referenced as `![alt](./file.png)`, never as a local path.
- **Environment, when the behaviour depends on it.** One line: the version or commit, the OS, and any provider or service it ran on.
- **Proven apart from guessed.** A fact the chat proved by running something is stated as a fact, with its proof (see Known). A cause or fix the chat only suspects goes on an `Open:` line, never as a fact.

The commit lookup, the GitHub check, and the upload are mechanical steps, not research. A skill that forbids digging still runs them.

## Readiness gate

A ticket can be written only when all three hold, from the conversation alone:

1. **Who and what**: the user-visible behaviour is stated. You can say who does what and what they see.
2. **Done means**: you can write the done checklist from the user's view. For `feat` and `fix` that includes the unhappy paths that change what gets built (see Unhappy paths). A missing one that the repo has no pattern for and that changes the work is a gap.
3. **Where**: the repo is known: the one the chat or a caller skill names for this issue, else the current folder's (`gh repo view --json nameWithOwner`), else the repo the conversation is clearly about.

For a `task`, "what" is the thing that must exist at the end, "done" is the code ticket being able to use it, and "where" is the platform and account on top of the repo. Unhappy paths do not apply.

Any one missing: stop. List the gaps in one short block, each as the question whose answer would close it. Name `/grill` as the way to close many at once, or `/triage` when the ticket is a `fix` or `perf` and the cause is not yet known. Write nothing on GitHub, except the `capture` issue that `file-issue` step 1 files for a raw thing.

## Types

Nine. The type is the leading word of the title.

| Type | Use when |
|---|---|
| `feat` | New user-visible behaviour |
| `fix` | Expected and actual behaviour differ |
| `docs` | Only prose changes |
| `refactor` | Structure changes, behaviour does not (includes debt and prefactor work) |
| `perf` | Same behaviour, measurably faster or lighter |
| `test` | Coverage only |
| `chore` | Deps, tooling, config, CI, build |
| `spike` | Time-boxed research; the output is a decision, not code |
| `task` | Work a person does in a platform outside the repo: an account, an app, a key, a bucket, DNS, billing. The output is a thing that exists, not a PR |

Security work is `fix` or `feat`. Design or UX work is `spike` until a behaviour is decided, then `feat`.

A `task` needs a person's login or hands. The complete-task skill drives it, and the person does only their own steps: a password, a passkey or 2FA check, a payment, a system permission pop-up, moving a secret. Setup an agent can run from a CLI with a token (`railway init`, `wrangler r2 bucket create`) is a `chore` that lands as a script. One task per platform and account: Railway and Cloudflare R2 are two tasks, two logins, two owners.

A ticket is **pure**: all code, or all human work. Walk the Done when list and ask of each line: can an agent tick it from the repo, with no login of the user's? A line that needs a person's login, a platform page, or a real account (set a variable, paste a secret, cut over DNS, log in as the user and prove it live) leaves the code ticket and becomes its own `task`. Human work the code needs first is a task that blocks the code ticket. Human work that comes after the code lands is a task blocked by the code ticket. The code ticket's Done when then ends on what an agent can prove alone: tests green, a local build, an image that starts, a doc that names the variables.

## Title

`<prefix><noun phrase>`, under 70 characters, no trailing period.

- **Style** comes from the repo convention (`style`): `bracket` gives `[feat] Export orders as CSV`, `colon` gives `feat: export orders as CSV`.
- **Word** is the type name, unless the convention maps it (`words`, e.g. the repo writes `bug:` where we write `fix:`).
- The epic parent uses `epic` in the type slot: `[epic] …` or `epic: …`.

Priority and size never appear in the title. They are labels.

## Size

The ruler is `../sizing/size.md`; read it. A ticket's size is a guess of its changed lines on that scale, from the files the chat and the lookup round name, said as one estimate line, as `L: about 300 lines, 6 files`. The PR's script measures the same scale, so the ticket's label and the PR's label mean the same thing. A ticket may be any size, XXL too.

Work whose parts can ship on their own, each with its own goal, goes to `file-epic` at any size: `file-issue` stops and names it. Focused work stays one ticket at any size.

A `task` has no size. Size measures code in a window; a task costs wall clock, and its `Lead time:` line carries that. Skip the scale and the lookup for size.

When the facts are unknown and the chat does not settle them, one read-only lookup round is allowed (see Lookup). Still unknown after that: pick the larger size and write the unknown under `Open` in Context.

XS and S get Steps when the steps can be written: every step names a file and line that the chat or the lookup actually showed, and no step needs a choice the chat did not make. Then write a `Steps` section (see Body) and add `ready-to-build`. The Steps are final: `make-plan` trusts them and takes its short path (no repo read for seams, no forks), and the executor gets a plan built from them. One step that would be a guess: no Steps, no label, and the size stays. M and up never carry Steps.

## Difficulty

The filer answers two questions, each low or high:

| Question | High when the ticket shows one clear sign, such as |
|---|---|
| **Unknowns**: how much must the builder work out that the ticket does not say? | a structure to design; a real choice the ticket leaves open; a clean way that is hard to see because the code is tangled or copied; many cases that interact (ordering, state, caching, parsing, work that runs at the same time); a cause nobody has found; a library, API, or platform new to the repo |
| **Stakes**: if the builder gets it wrong, how far does it reach, and would we catch it? | other parts rely on what changes (a schema, a public API, a saved file format, a shared script); later work will be built on it; a mistake would be silent; a mistake is hard to undo (lost data, a security hole, money, a migration that ran); nothing quick shows it works |

Both low is `easy`. One high is `medium`. Both high is `hard`. The signs are examples, and the filer may name another. Low is the default: a high answer names a fact from this ticket, such as a file, a caller, or a test that does not exist. When the filer looked for one named sign and could not settle it, the answer is high and its line says what it could not tell. The filer rates from the facts it already has and runs no extra lookup for it.

The label is `difficulty/<level>`. The lines go under Context:

```
- Difficulty: <level>
  - Unknowns: <low|high>. <why>
  - Stakes: <low|high>. <why>
```

A `task` and an epic parent have neither.

## Labels

- **Size**: always one, from the convention's `size` map.
- **Difficulty**: one, `difficulty/easy`, `difficulty/medium`, or `difficulty/hard`, on every code ticket, per § Difficulty. Never on a `task` or an epic parent. Created on first use.
- **Priority**: only when the user named one in this request. Words map as in the table below. Never ask for one, never infer one.
- **Ready to build**: `ready-to-build`, on every ticket that carries Steps (see Size). It says the Steps are final. `make-plan` reads it as "trust the Steps" and takes its short path (`../plan/plan.md` § Ready-to-build); the ticket still gets a plan before it goes to an executor. Created on first use. Never on a `task`, even though a task always carries Steps: the label means code steps a plan can be built from.
- **Manual**: `manual`, on every `task` and on nothing else. It is the one label a task carries: no size, no `ready-to-build`. `make-plan` skips tickets that carry it, and lists them before planning an epic or a run. Created on first use.
- **Type**: no label. The prefix carries the type. Exceptions, both only when the repo already has them: pass `--type <Name>` when the repo (an org repo) has issue types matching ours; add the repo's existing type label when it keeps such labels. Never create a type label.
- **Plain names**: labels are plain text, no icon. A name in a command or a convention (`ready-to-build`, `size/M`) means the repo's existing label of that name, matched case folded. Only a label the repo lacks is created, from the block below. A repo's labels are used as they are and are never renamed. One color per family (the block below) tells families apart at a glance; the text tells labels apart inside a family.
- **In a gh command**: gh reads `--label`, `--add-label`, and `--remove-label` as a comma list, so each label name goes in double quotes, with a `"` inside it written twice. The single quotes around that are the shell's, so a `'` inside the name is written `'\''`. Example: `--add-label '"Size, Small"'`, and `--add-label '"Size: '\''S'\''"'` for `Size: 'S'`. `gh label create` takes the name as it is.

| User says | Level |
|---|---|
| p0, urgent, critical, blocker, asap | p0 |
| p1, high, soon, important | p1 |
| p2, medium, normal | p2 |
| p3, low, someday, nice to have | p3 |

## Assignee

Every new issue these skills create is assigned to the user who runs them: `--assignee @me` on `gh issue create`. `@me` is the login `gh` is signed in as, the user's own, also on a cloud executor, whose `gh` runs on the user's token.

- **Someone else.** The user names another person in the request (`assign it to @bob`): `--assignee <login>` instead.
- **None.** The user says no assignee: no flag.
- **Rewritten in place.** An issue rewritten in place (§ Origin bug, § Origin seed) keeps the assignees it has.
- **Check first.** On github.com, `gh` creates the issue, then assigns it in a second call. A refused assign leaves the issue made, with no URL printed. So before the first create of a run, check the login: `gh api repos/<owner>/<repo>/assignees/<login> --silent`, where `<login>` for `@me` is `gh api user -q .login`. Exit 0: use the flag. Any other exit: create with no flag, and add `Not assigned: <login> cannot be assigned in <owner>/<repo>.` to the report.
- **Never twice.** A create that fails after the check: do not create again. Look for the issue in the repo's newest issues, which are read live, not from the search index that lags behind a new issue: `gh api "repos/<owner>/<repo>/issues?creator=<login>&sort=created&direction=desc&per_page=10" --jq '.[] | select(.pull_request == null) | "\(.html_url)\t\(.title)"'`. Report the one whose title matches exactly, with `Not assigned: <gh's error line>.` None matches: report the error and stop.

## Body

Write it to a temp file, pass it with `--body-file`. Four sections, in this order. XS and S add a fifth, `Steps`, after Done when, when the steps can be written (see Size). `Docs to write` comes last, only when the chat settled doc text (see Docs to write below). Every line is from the user's view: what someone sees, runs, or gets. Without Steps, implementation plans and file-by-file instructions stay out; the worker owns those. With Steps the ticket owns them.

```markdown
## What to build
The end-to-end behaviour this ticket makes work. Who does what, and what they
see at the end. Two to six sentences.

## Done when
- [ ] One observable outcome per line. Something you can click, run, query,
      or read. The list is complete: when every box is ticked the ticket is done.
- [ ] For feat and fix: what the user sees on each unhappy path that applies
      (error, empty, slow or loading, bad input, no permission). Same shape
      as the happy lines. A state that does not apply is named under Out in
      Scope.

## Steps
(XS and S when the steps can be written. See the Steps rules below.)
1. In `path/to/file:42`, <one concrete change>. Copy the shape of `path/to/other:17`.
2. …
N. Add or update `path/to/test.ts`, case `<name>`. Run `<command>`; it passes.

## Scope
**In:** the behaviour above and only that.
**Out:** the nearby things a worker would reach for, named so they can leave
them alone.
**Noted for later:** (epic sub-issues only) work that belongs to a sibling
ticket, each as `#N owns <thing>. Do not build it here.`

## Context
- Files: a permalink for every place the chat or lookup named (see Written
  for a stranger), such as
  `https://github.com/acme/shop/blob/<sha>/path/to/file#L42`.
- Terms: glossary words this ticket uses, when a glossary exists.
- ADRs: `docs/adr/NNNN-slug.md`, when one governs this area.
- Related: `Blocked by #N (<why>)`, `Blocks #M (<why>)`, `Part of #P`.
- Known: facts the chat proved by running something, one per line, each
  with its proof (see Known). Drop the line when none.
- Open: facts you could not settle, one per line. Drop the line when none.
- Difficulty: <easy|medium|hard>, per § Difficulty. A `task` has none.
  - Unknowns: <low|high>. <why>
  - Stakes: <low|high>. <why>

## Docs to write
### `CONTEXT.md`
~~~markdown
<the glossary entry, word for word as agreed>
~~~
### `docs/adr/<next>-no-job-queue.md`
~~~markdown
<the whole ADR, word for word as agreed>
~~~
```

Type variants:

- `fix`: inside **What to build**, three labelled lines: `Expected:`, `Actual:`, `Repro:` (numbered steps or a command).
- `perf`: inside **What to build**, two labelled lines: `Baseline:` the number now, with its unit, the median and spread of how many runs, the command, and the machine; and `Target:` the number to reach, the user's, in the same metric and unit. One Done-when line names the Target.
- `spike`: replace **Done when** with `Question:` (one line), `Time box:` (a duration), `Output:` (where the decision is written, usually an ADR or a comment on this issue).
- `task`: see Task body below.

Drop a Context bullet that would be empty. Keep the four headings.

### Docs to write

Doc text the chat agreed on, most often in a grill, that becomes true only when this ticket's code lands: a glossary entry, an ADR, a line in a README or a spec. It waits here, not in the doc, so no doc says what the code does not do yet. The PR that ships the code writes it, word for word.

- One `###` heading per file, the path in backticks. Under it the full text, as agreed, fenced with `~~~markdown` and `~~~`, so a code block inside the doc stays whole. Never a summary: the builder copies it and does not write it again.
- A new ADR has no number yet: `docs/adr/<next>-<slug>.md`. The build takes the next free number on its base.
- Text that is true already, like "we will not build X", rides on the first code ticket of the same work. With no code ticket at all, it is not here: the grill ships it in a docs PR.
- A later decision that changes the text edits the entry. Text that never shipped needs no superseded ADR.
- An overturned ADR is two entries, per `../adr/adrs.md` § Overturning an ADR: the new ADR's full text, and the old ADR's file with its new `status:` line alone.
- A ticket closed with no PR takes its text with it.

### Task body

The reader is a person, or the complete-task agent, in a platform they may not know, doing it cold. The four headings stay. Inside them:

```markdown
## What to build
What must exist at the end, and which code ticket needs it. Two sentences.
- **Where:** the platform, the account, the page. `developer.x.com, the Perch account, Projects`.
- **Bring:** what to have in hand before you start: a login, 2FA, a card on file.
- **Lead time:** the wait between doing it and being able to use it, or `none`. `about 3 days, X reviews the app`.
- **Hand back:** the names to save when it is done, one per line. Names only; where each value lives is the person's choice.
  - `X_CLIENT_ID`
  - `X_CLIENT_SECRET`. Secret: never paste the value into this issue or a PR.

## Done when
- [ ] The thing exists, as seen in the platform: <what the page shows>.
- [ ] Every Hand back name is saved.
- [ ] The blocked code ticket can use it: <the command or check that proves it>.

## Steps
1. …

## Scope
**In:** the thing above and only that.
**Out:** nearby platform work that is its own task or nobody's.
**Noted for later:** (epic sub-issues only) as for any ticket.

## Context
- Docs: the platform page each step came from, as a URL.
- Related: `Blocks #N (<why>)`, `Part of #P`.
- Known, Open: as for any ticket.
```

Every credential in Hand back carries the warning on its line. The value of one never appears in an issue, a comment, or a PR.

Steps are always written. They come from the platform's docs, fetched in the one lookup round, whose brief asks for the web (see Lookup). Each step names the page, the button or field, and the value to enter. A step with no doc source goes under Open as the question it leaves, never into Steps. The last step is the proof: the check that shows the code ticket can use the result.

`Lead time:` is what `file-epic` reads to place the task: a wait of days puts the task in the first phase, whatever phase needs it.

### Unhappy paths (feat and fix)

A Done when list written by reflex holds only the happy path. The worker then guesses what the user sees when things go wrong. So for every `feat` and `fix`, walk five states before the list is done:

| State | Question |
|---|---|
| Error | The action fails. What does the user see? |
| Empty | There is nothing to show. What does the user see? |
| Slow or loading | The action is slow. What does the user see meanwhile? |
| Bad input | The input is wrong. What stops it, and what says so? |
| No permission | The user may not do this. What do they see? |

The states are not screen-only. An API, a job, or a CLI has the same five; the answers look different: a status code and body, `200` with `[]`, a timeout or partial result, `400` naming the field, `403`.

Each state that applies becomes one Done when line, as observable as the happy lines: "Wrong file type shows `Only CSV files` under the field". Each state that does not apply is named under **Out** in Scope, so the worker knows it was a choice. Never write "errors are handled" or "edge cases are covered". Those are not outcomes.

When the chat did not settle a state, in this order:

1. **The repo has a pattern.** Most apps already show errors, empty lists, and spinners one way. The lookup round finds it. The Standard's rule for the state comes first; the code's way is the pattern only where the Standard has none. Copy it and name the file: "Error shows the toast from `ErrorToast.tsx:12`". No question.
2. **No pattern, and the choice does not change the work.** Empty-state text, a spinner's place. Pick a sane default, write it as the line, and add one line under **Open** in Context: "Empty text is a guess." The user fixes it in the issue. No round trip.
3. **No pattern, and the choice changes the work.** Retry or roll back, keep half the data or none. This is a product decision. The gate fails. Ask.

Ask as one short block, not one question per state. Each line is a state, your proposed default, and it wants only `go` or a change:

```
Unhappy paths, tell me which are wrong:
- Upload fails: show error, keep nothing. Retry is out.
- File over 10 MB: reject before upload, show the size limit.
- Loading: spinner on the button, page stays usable.
Say go, or edit a line.
```

`go` or an edited line closes it. Then write the issue.

### Known (when the chat ran something)

Sometimes the chat already ran the thing: called the vendor's API, sent the webhook, tried the library against real data. What came back is a fact the repo does not hold, and the next stage will go looking for it again unless the ticket carries it. So each fact the chat proved by running something becomes one **Known** line in Context, with its proof:

- the auth that worked: the kind, and where the credential lives, never the value;
- the request and response shape as seen, where it differs from the docs;
- a limit that was hit: rate, size, timeout, page size;
- the command that shows it, pasted in the issue, and the day it ran; a script counts only when it is in the repo.

One line, one fact, one proof: "Refunds on ACH come back `status: pending`, not `succeeded`: `POST /v1/refunds` on an ACH charge in test mode, 2026-09-08". A fact the chat only read about is not Known. It stays out, or goes under Open when it still needs proof.

### Steps (XS and S when the steps can be written)

Three to seven numbered steps a worker can follow cold, in order, each from a line seen in the chat or the lookup (see Size). A `task` has its own Steps rules under Task body.

- Each step names one file and line, one concrete change, and, when it is not obvious, how to see it worked.
- At least one step points at an existing pattern to copy: "like `statsController.js:40`", a line that follows the Standard's way for the job when it names one, per § Lookup. Never describe a shape the code already shows.
- The last step is the test: the file, the case name, the command that runs it.
- Concrete words only. Name the route, the field, the label text, the enum values. "Nicer", "cleaner", "handle errors properly" are not steps.

Bad:

```
1. Add a user stats endpoint.
2. Make sure it is tested.
```

Good:

```
1. In `src/api/routes.ts:88`, add `GET /users/stats` next to `/orders/stats`.
2. In `src/api/statsController.ts`, add `userStats()` shaped like
   `orderStats()` at line 40: return `{ count, avgSignupAgeDays }` from the
   `users` table.
3. Add case `returns user count and average signup age` to
   `src/api/statsController.test.ts`. Run `pnpm test statsController`; it
   passes.
```

The good one names the route, the response shape, the data source, the file to copy, and the test. The bad one leaves all of that to the worker. That is a planning ticket wearing an XS label.

## Lookup

Reach for the code only when the chat leaves a size fact or a Context fact unknown. One round, read-only. Start explorers per `../subagents/facts.md` § Skill agents, with the brief inline. Ask for exactly the missing facts: the seam, the files, the tests that cover them, and the file count per package whenever the work may touch more than one (a wide refactor, a `feat` that spans server and web). For `feat` and `fix`, also ask what the repo's Standard, `CODING_STANDARDS.md` and the `docs/standards/` files it links to, says for errors, empty states, loading, bad input, and no permission, and how the repo already shows them near this place, with file and line, so the unhappy-path lines can copy it. When the ticket looks XS or S, add to the brief: the exact lines that change, the pattern to copy (the way the Standard names for the job when it names one, else the nearest existing pattern, with any way the Standard marks `Old way:` named as such), and the test file and command that cover the place. Steps are written from those, and only from those. For a `task`, the round is one reader whose brief asks for the web, against the platform's own docs: the page for each step, the fields and values, the review or approval wait, and the check that proves the result works. The round is done when every fact you listed came back or came back as "not found". No second round.

## Repo convention

`owner/repo` in this file is the repo the gate's Where line found. Every `gh` command here names it with `--repo`, so a run in one checkout files into another.

Load once per repo, with `issue_conventions.py`, the script next to this file:

```bash
CONV="issue_conventions.py"
python3 "$CONV" get owner/repo
```

**Hit**: use it. **Miss**, or the user said "relearn": learn now.

```bash
gh issue list --repo owner/repo --state all --limit 30 --json title -q '.[].title'
gh label list --repo owner/repo --limit 200 --json name,description -q '.[] | "\(.name)\t\(.description)"'
```

- `style`: most titles look like `[bug] …` gives `bracket`; `bug: …` or `feat(scope): …` gives `colon`; no pattern gives `bracket`.
- `words`: when the repo's titles use a different word for one of our types (`bug` for `fix`, `feature` for `feat`), record it.
- `size`: labels that clearly denote size (`size/S`, `Size: Small`, `effort-large`, bare `S`), matched case-insensitively across separators, mapped onto XS, S, M, L, XL, XXL. A repo that has three sizes but no XS: map XS to its smallest. A repo that has size labels but no XL or no XXL: take its L label with the size word swapped (`size/L` gives `size/XL` and `size/XXL`, `Size: Large` gives `Size: XL` and `Size: XXL`), created on first use. A repo with no size labels: `size/XS` to `size/XXL`, created on first use when a ticket needs one. A saved map with no XL or XXL reads as `MISS`: learn again.
- Priority: the shared store. `python3 issue_conventions.py priority-get owner/repo`. On miss, learn as capture does (exact `p0..p3` names, a `priority/…` or `priority: …` family, or words: p0 = critical else high, p1 = high, p2 = medium, p3 = low; none = `p0`, `p1`, `p2`, `p3` created on demand) and save with `priority-set`.

Save with `set` only when at least 5 titles were seen; otherwise use the defaults for this run and leave the store empty so the repo is learned later.

Label creation, only for labels this file names and only when `gh` fails on them:

```bash
gh label create --repo owner/repo "size/XS"  --color BFDADC --description "0-9 changed lines"
gh label create --repo owner/repo "size/S"   --color 7FC8CC --description "10-29 changed lines"
gh label create --repo owner/repo "size/M"   --color 3FA9B0 --description "30-99 changed lines"
gh label create --repo owner/repo "size/L"   --color 1B7A82 --description "100-499 changed lines"
gh label create --repo owner/repo "size/XL"  --color 0F5C62 --description "500-999 changed lines"
gh label create --repo owner/repo "size/XXL" --color 0A3F44 --description "1,000+ changed lines"
gh label create --repo owner/repo "ready-to-build" --color 0E8A16 --description "Steps in the body are final; make-plan trusts them and takes its short path"
gh label create --repo owner/repo "manual" --color 6E7781 --description "Work in a platform outside the repo; /complete-task drives it"
gh label create --repo owner/repo "waiting" --color D4C5F9 --description "A task that waits on someone outside; the task turn moves on"
gh label create --repo owner/repo "difficulty/easy" --color F4C2E0 --description "Easy: Unknowns and Stakes both low"
gh label create --repo owner/repo "difficulty/medium" --color E26FB4 --description "Medium: Unknowns or Stakes high"
gh label create --repo owner/repo "difficulty/hard" --color A8236F --description "Hard: Unknowns and Stakes both high"
```

**PR size label.** make-pr, ready-pr, and build-in-cloud first look for a size workflow on the PR's base branch, whatever the checkout is on: `git fetch --quiet origin <base>`, then `git grep -il size origin/<base> -- .github/workflows`, and read each hit with `git show <hit>`; a hit already reads `origin/<base>:<path>`. A workflow that puts size labels on PRs (`pr-size-labeler`, `size-label`, a `labeler` with size rules, or its own script) is a size workflow, and it owns the label. Its label names come from its config, mapped onto XS to XXL the way the `size` line above maps a repo's labels; one with fewer bands has only those.

With a size workflow, the skill puts on no size label and creates none. The PR's size is the size label the workflow put on, mapped to its letter, read once the workflow's run on the PR's head is done; `size.py`'s count is not used. Find the run with `gh run list --repo owner/repo --workflow <its file name> --commit <head SHA> --json databaseId,status,conclusion`, which finds a `pull_request_target` run too; wait for one not done with `gh run watch <id> --repo owner/repo --exit-status`, which exits non-zero when the run fails; then read the labels with `gh pr view <n> --repo owner/repo --json labels -q '.labels[].name'`. Each size the skill reports is that letter, a forecast line such as `Issue said S; the PR is M` too. No run on the head a minute after the push, a run whose conclusion is not `success`, or no size label once it is done: the size is not read, and the report says why, since the label left on the PR may be the last head's.

With no size workflow, make-pr and ready-pr find a repo's size labels, XS to XXL, the way the `size` line above reads them: the saved map from `get`, else the labels that clearly name a size in `gh label list --repo owner/repo --limit 200 --json name -q '.[].name'`. A repo with no size labels: no PR label, and none created. A repo with size labels that lacks the one a PR needs, as `size/XXL` the first time: create it from the block above, then retry once.

Priority labels: `p0` `B60205`, `p1` `D93F0B`, `p2` `FBCA04`, `p3` `FEF2C0`, a heat ramp. Seed: `seed` `C5DEF5` and bug: `bug` `8250DF`, both owned by `capture`.

One hue per family, never reused: size teal, priority red to yellow, ready-to-build green, manual grey, seed light blue, bug purple, difficulty pink.

A label the convention names that no longer exists: `forget` the repo, learn again, retry once.

## Duplicates and seeds

Before creating, two searches on the same 2 or 3 keywords. First the open issues:

```bash
gh issue list --repo owner/repo --state open --search "<2 or 3 keywords>" --limit 10 --json number,title,labels,url
```

- A result that is clearly the same work and is **not** a seed: show it and stop. Nothing is created.
- A result that is clearly the same work and carries the `seed` or `bug` label, or a seed or bug number the conversation named: it is the **origin**. Continue.

Then the closed issues, so work that comes back keeps its history:

```bash
gh issue list --repo owner/repo --state closed --search "<2 or 3 keywords>" --limit 10 --json number,title,url
```

- A result that is clearly the same work does not stop the run. The new issue's Context gets `#<n> (closed)` on its Related line, one per match, or a line `- Related: #<n> (closed)` when it has none.
- The search fails: go on without it, and say in chat `Closed-issue search failed: <first error line>. Filed without it.`

### Origin bug

A `bug` label, or a bug issue the conversation named, like the one `/triage #42` read. `file-issue` does not create a new issue. It rewrites the bug into the ticket, so the number, the comments, and the links stay:

```bash
gh issue edit --repo owner/repo <bug> --title "<title>" --body-file "$f" [--remove-label '"bug"'] \
  --add-label '"<size label>"' [--add-label '"<ready-to-build label>"'] \
  [--add-label '"<priority label>"'] [--type <Name>]
```

Each label name goes in double quotes, per § Labels. The new body keeps the reporter's words: the old body goes at the end of Context, in `<details><summary>Original report</summary>…</details>`. Skip it when the old body only restates the new one, as a short `[bug]` from `capture` does. Remove `bug` only when the issue carries it.

### Origin seed

An issue with the `seed` label. It is rewritten in place, like an origin bug: the number, the comments, and the links stay, and nothing is closed. A ticket: the seed becomes the ticket. An epic: the seed becomes the parent, and the sub-issues go under it.

```bash
gh issue edit --repo owner/repo <seed> --title "<title>" --body-file "$f" \
  [--remove-label '"seed"'] [--add-label '"<label>"' …] [--type <Name>]
```

The labels are the ones a new issue of that kind gets, each in double quotes per § Labels. The old body goes at the end of Context, in `<details><summary>Original seed</summary>…</details>`; skip it when the new body restates it. A bug that grows into an epic becomes the parent the same way.

## Report

Put the URL on the clipboard with `../copy.sh`, the script in the folder above this file. Call it by its absolute path: `<core>` is the folder you read this file from, not the working directory.

```bash
printf "%s" "<url>" | bash "<core>/../copy.sh"
```

Exit 0: the URL is on the clipboard. Say so in one line. Any other exit: print the URL on its own line and say `Clipboard copy skipped.`
