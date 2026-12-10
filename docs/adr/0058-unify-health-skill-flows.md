---
status: amended by ADR-0080
---

# Five codebase-health skills share one post-report flow

The five codebase-health skills (`improve-architecture`, `audit-coding-standards`, `prune-codebase`, `improve-ci`, and `retrospect`) previously ended in three different ways: the three clean-codebase skills called `grill` with `Close out: text.` and filed loose single issues or `capture` seeds, `improve-ci` paused for manual confirmation and handed filing to `grill`, and `retrospect` skipped `grill` and asked for card numbers before filing loose issues or `capture` seeds.

All five skills now follow one shared 5-step post-report flow:

1. Start `grill` immediately after writing the report with `Close out: text.` (skip `grill` only when zero choices are open).
2. Run `gap-checker` once on the settled decisions whenever there are two or more findings, including zero-choice runs, and resolve any findings in chat.
3. Build one consolidated Change list grouping related findings into fewer tickets, alongside any open-issue comments, ADRs, rules, or local edits, and confirm it in chat.
4. File each repo with two or more tickets through `file-epic` (bypassing its one-ticket XL check while keeping its cutting and review step) and each repo with one ticket through `file-issue` with `No capture.` (listing missing details in chat instead of calling `capture`). `retrospect` keeps multi-repo filing and open-issue comments.
5. Run local writes only after issues exist (including after resuming a failed epic with `continue`). For skills with no local code edits (`improve-ci`, `retrospect`), an already-true ADR rides on the first code ticket under `## Docs to write`, or opens a docs PR via `make-pr` when zero tickets are filed (or prints in chat when the ADR belongs to another repo).

None of the five skills calls `capture` or creates seed rows. Unclear findings are settled in `grill` or dropped so every issue filed from a health run is clear and actionable.

## Considered options

- Hand filing to `grill` for all five skills. Rejected because `prune-codebase` and `audit-coding-standards` need newly filed `#<n>` issue numbers for local writes, and `retrospect` files across repos and comments on open issues.
- Keep `file-issue` loose tickets for multi-ticket runs. Rejected because grouping a run under one parent epic makes tracking easy and lets `/orchestrate` execute the whole batch.
- Keep `capture` for unclear findings. Rejected because parking vague seeds during an audit creates unclear backlog tickets instead of resolving or dropping them in `grill`.
