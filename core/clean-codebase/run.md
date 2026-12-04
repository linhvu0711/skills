# The clean-codebase run

Paths in this file are relative to its own folder, after links are followed. Before you run or read one, put that folder's absolute path in front of it.

The steps every clean-codebase skill runs on a repo: scan and report, here, then the five steps of `health-flow.md`: grill, gap check, change list, file, and writes. The skill that reads this file gives four things the steps ask for, each in its own section, and may give a fifth:

- **Kinds**: the report kinds it finds, each an `id` and a `title`, and for each kind of row its advice and when a row needs the user's choice. It may also give the order of the rows, as `hottest first`.
- **Search**: for each kind, how search tools find its places, before any helper reads. One search may serve every kind.
- **Helper**: for each kind, the skill agent that judges a batch of its places, how big a batch is, and what its brief pastes in. One helper may judge every kind in one pass.
- **Apply**: which rows become a ticket, with the type of each when the skill names one, and the writes the skill makes after filing: which steps of § Writes it has, and its own edits.
- **Talk**, when the skill has one: what a decision asks for its kinds, and each step that runs during the grill when the user asks for it.

Words such as **Row**, **Known**, **Came back**, **Keep and mark**, **Change list**, and **Run table** mean what `../../CONTEXT.md` § Clean codebase says.

The run reads the whole repo and has no time limit. A big repo takes long, so print one line as each step starts, with what it holds, as `Scan: 1,240 files, 38 helpers.` or `Grill: 4 decisions.`

The run makes no commit, no branch, and no pull request. Until the user's go, it files and writes nothing.

## Scan

1. **Scope.** The whole repo, or the folder the user names, any way they name it. A named folder that does not exist: say `No folder
   <path> in this repo.` and stop. Leave out what the repo does not own:
   vendored and generated files, gitignored files, lockfiles, and embedded sources.
2. **GitHub.** Once:

   ```bash
   gh repo view --json nameWithOwner,hasIssuesEnabled,isArchived
   ```

   It fails, issues are off, or the repo is archived: the run is in no-GitHub mode (§ No GitHub). Hold the error line, or `issues are off`, or `the repo is archived`.
3. **Span.** What "new" means for this run. Read the Run table (§ Run table). Its last line for this skill gives the span start: that date and commit, as `since the last audit-tech-debt run, 2026-11-01 at 9c1d2e3`. No line for this skill: pick the span from the pace of the repo, as `git log --since=<date> --oneline | wc -l` shows it, with no fixed number, and say why in the phrase, as `the last 3 weeks: about 40 commits a week, no earlier run`. Hold the phrase as `new`, and the span start as a date.
4. **Places.** Run the skill's § Search on the scope, for each kind, or once when it serves every kind. Hold `HEAD`'s short SHA as the run's commit.
5. **Judge.** Batch each kind's places as the skill's § Helper says, about ten files per batch, per `../subagents/facts.md` § Brain and hands. Start each kind's helper on each of its batches per `../subagents/facts.md` § Skill agents, all in one message. A helper that judges every kind starts once per batch, not once per kind. Each brief holds the batch's files, the span start, and what the skill's § Helper says to paste in. Each place comes back with its `path:line`, its text, its row kind, its evidence label (`Seen` or `Inferred`, per `../subagents/facts.md` § Evidence labels) and proof, and `new`: its line is newer than the span start.

Done when every helper came back.

## Rows

Group the places into rows. A row is one kind of problem: every place it shows, its advice, one reason, and whether it needs the user's choice. The skill's § Kinds says how its places group. The advice is `fix`, `keep-and-mark`, or `fine` (not a bad example). `choice` is true only when the right answer needs a fact only the user holds, such as whether a hack is still needed; every other row has a clear answer, its advice.

A row is **Still spreading** when one of its places is new.

The rows go in the rows file in the order the skill's § Kinds gives, else as they came back.

The rows file's shape, every key and its values, is the one `build_report.py` checks; its problem lines name each fault. A skill whose report shows each row as a card, with a before and an after diagram, sets `view` to `cards` and gives each row a `card`; its § Kinds says what a card holds.

## Known and Came back

GitHub mode only. For each row, search the repo's issues by its words and by a place's path:

```bash
gh issue list --state all --search "<2 or 3 words of the row>" --limit 20 --json number,title,url,state,closedAt
```

- An open issue that is clearly this row's problem: the row's `state` is `known` and its `ticket` that `#<n>`. A Known row gets no question and no change, so its `choice` is false.
- A closed issue whose problem is in the code again: `state` is `came-back`, `ticket` that `#<n>`. It is asked like any other row.

A failed search: the rows stay as they are, and `not_checked` gets the line `Known and Came back, <the error line>`. In no-GitHub mode, `not_checked` gets `Known and Came back, <the line held at Scan>`.

## Report

1. Write the rows file to `$HOME/.agents/artifacts/codebase/clean-<skill>-<owner>-<repo>.json`. `<owner>` and `<repo>` come from the `origin` remote URL; a repo with no `origin` uses `local` and its folder name. Create the folder when needed. The file never goes into the repo it reads. `changes` lists what the change list will hold, one line per part with its count, as `Comment edits: 251 in 40 files` or `Tickets: 2`. `kinds`, `changes`, and `rows` are lists, written even when empty as `[]`; the builder stops on one that is missing or not a list. `not_checked` lists each check the run could not do, one line each with why, as `Old API use, no web access`; the page shows each as `Not checked: <line>`. Leave it out when every check ran.
2. Build the page:

   ```bash
   python3 build_report.py "$HOME/.agents/artifacts/codebase/clean-<skill>-<owner>-<repo>.json"
   ```

   It prints `page: <path>`. Problem lines on stderr name each fault in the rows file: fix the file and build again.
3. Serve it with the shared serve script, which prints its URL:

   ```bash
   URL=$(../page/serve.sh "$HOME/.agents/artifacts/codebase" "clean-<skill>-<owner>-<repo>.html")
   ```

   The script exits with an error (no free port, or the server does not give back the file): chat gets its error line and the `.html` path, and the run stops.

   Then open it in the user's browser: `open "$URL?v=$(date +%s)"` on macOS, `xdg-open "$URL?v=$(date +%s)"` on Linux. The `v` makes a rerun on the same repo show the new page, not the cached one.

   **Headless host** (`command -v open xdg-open` finds neither, or the open command exits with an error, as `xdg-open` does on a Linux host with no display): there is no browser to leave the page in. Give no local URL. Publish the page with the `to-artifact` skill and give the artifact link in place of the URL. When the open command failed, chat also gives its error line, so the user can fix the browser setup. Publish fails: say why, give the `.html` path, stop.
4. Chat gets the URL, or the artifact link, and the page's summary line.

No rows and nothing in `changes`: the page says `I found nothing to change.`, and the run ends there. It asks nothing, files nothing, and writes nothing. No rows with a change, such as Sources table dates the research checked again: the page says `I found nothing to fix.`, and the run goes on to § Health flow, whose grill has no decision.

## Health flow

Read `health-flow.md` and follow it whole, from its step 1. It asks for four things; this run gives them:

- **Finds**: the rows. Each row's id, as `R2`, its advice, and its `choice` are the ones the rows file holds. Its type is the one the skill's § Apply names, else the leading word of an issue title per `../github/issue-rules.md` § Types, and its size is by `../sizing/size.md`. A Known row is a known find with no change. A Came back row is a find like any other. A row answered `fine` files nothing and writes nothing. Only the rows the skill's § Apply names as ticket rows go into tickets.
- **Repos**: this repo.
- **Talk**: the skill's § Talk, when it has one.
- **Writes**: § Writes, with the rows whose `#<n>` each write links, as the skill's § Apply says.

In no-GitHub mode, the line held at Scan is the error line of the flow's step 3: a change list with a ticket ends the run there.

## Writes

The health flow runs these at its step 5, after every ticket of the change list exists, also after a `continue` that files the rest of a failed epic. Each `#<n>` is the issue the flow's step 4 filed for that row. In this order:

1. **ADRs.** Each ADR that is true already, as `docs/adr/<next>-<slug>.md` in the repo's ADR folder (`docs/adr/` when it has none), `<next>` the next free number. They come before the skill's edits, so an edit can link one. An ADR for work in a ticket went into that ticket.
2. **Edits.** The skill's own edits, per its § Apply.
3. **Rules.** Each rule and lint setting, by `../coding-standards/standard.md` § Add one rule and § Lint settings.
4. **Docs.** Each other doc entry that is true already, in its file.
5. **Run table.** One line, per § Run table.

Every skill runs steps 1, 3, 4, and 5 when it has an entry for them; step 2 runs only when the skill's § Apply gives edits.

Last line: `Ready for a pull request` when `git status --short` shows a file the run changed. Otherwise the ticket lines are last.

## Run table

The table in `$HOME/.agents/artifacts/codebase/runs-<owner>-<repo>.md`, `<owner>` and `<repo>` as for the rows file in § Report. It lives outside the repo, so a run that only files tickets leaves the repo clean and needs no pull request. No file yet: create it, and its folder when needed, as

```
# Runs

One line per clean-codebase run. The next run of a skill reads its last line to know what is new.

| Skill | Date | Commit |
|---|---|---|
```

Add `| <skill> | <date> | <the run's commit> |`. Only § Writes adds a line, so a run that found nothing, stopped before the go, or could not file adds none.

## No GitHub

GitHub cannot be reached, issues are off, or the repo is archived. The scan, the report, and the health flow's grill, gap check, and change list run; § Known and Came back is skipped. A change list with a ticket ends the run at the flow's step 3: nothing is filed and no file is written. A change list with no ticket needs no GitHub, so its writes run.

The check cannot see whether the login may file issues. A login that may not is caught when its first filing fails, at the flow's step 4, before any file is written.
