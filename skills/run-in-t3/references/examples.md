# Examples

In each example the harness is `claude`, so each `route`, `thread`, and `text` call also holds `--harness claude`.

**User:** `/run-in-t3 https://github.com/acme/shop/issues/42`, in a T3 chat; #42 is `size/S` and `difficulty/easy`.

`kickoff.sh route acme/shop 42` gives step `ship`, model `gemini-4-neon`, effort `medium`, and fallback `claude-opus-5-6` at `medium`. `kickoff.sh thread acme/shop ship 42` gives `message` `$ship --here #42`. T3's model list holds `gemini-4-neon` under Antigravity, with effort option `thought_level`, and the project with that `workspaceRoot` is found. One thread launch, and its first turn still runs after the wait. Nothing is left and the chat held only the command, so archive it. Say `#42 Export orders as CSV → [#42 Export orders as CSV](t3-thread://v1/…) · /ship · gemini-4-neon medium (default) · size S`, then `Archiving this chat.` Stop.

**User:** `/run-in-t3 42`, in a T3 chat that opened PR #80, which is not merged yet.

The thread starts as above. The chat's own PR is unfinished work, so do not settle. The report's last line is `Kept open: PR #80 is not merged`. Stop.

**User:** `/run-in-t3 12 and 14 together, 15 alone`; #12 is `size/S` and `difficulty/easy`, #14 `size/M` and `difficulty/medium`, #15 `bug`.

`route` gives #12 and #14 `ship`, #15 `triage`. The words group the two tickets and give #15 its own thread: `thread acme/shop ship 12 14` gives `message` `$ship --here #12 #14`, model `gemini-4-neon`, effort `medium`, fallback `claude-opus-5-6` at `medium`, reason `size M of 2 tickets`; `thread acme/shop triage 15` gives `$triage --here #15` at `medium`. With no words after `12 14 15`, ask first: two steps.

**User:** `/run-in-t3 44, triage it`; #44 is `size/S`.

`route acme/shop --pick 44=triage 44` gives step `triage`, effort `medium`, reason `you picked /triage`. `thread acme/shop --pick 44=triage triage 44` gives `$triage --here #44`. With no pick, the size label gives `/ship`.

**User:** `/run-in-t3 16`; #16 has no label, and its body says the export button does nothing.

`route` gives stage `unlabeled`. The body names something broken today, so the guess is `triage`. `route acme/shop --answer 16=triage 16` gives effort `medium`. Post `Proposals. …` and `#16 Export button · /triage · claude-opus-5-6 medium · broken today · "clicking Export does nothing"`, and wait. The user says `all yes`: `kickoff.sh label acme/shop 16 triage` writes `bug` to the Label store and prints `labeled #16 bug`, and `route` now gives step `triage` from the label.

**User:** `/run-in-t3 42 with sonnet xhigh`, in a session about acme/shop.

Pass `--model sonnet --effort xhigh` to `route` and to `thread`. The step still comes from the Router. `sonnet` maps to the first `claude-sonnet-` id.

**User:** `/run-in-t3 42`, in a terminal outside T3 Code.

The script says `stop: not inside T3 Code`. Show it. Stop. Nothing started.

**User:** `/run-in-t3 42` for a repo whose checkout is not a T3 project yet.

`thread` adds it and says `project` `added`. Step 7 finds the new project.

**User:** `what would /run-in-t3 do for issue 70?`

Run only `kickoff.sh route`, which writes nothing, and answer from its line: the step, the effort, and the reason. Run no `thread` and start nothing.

**User:** `/run-in-t3 the export button does nothing when I click it`, in a session about acme/shop that has not looked at it yet.

No issue and no skill named; something is broken today, so the guess is `triage`. Write the user's sentence to the file, with no facts block. `kickoff.sh text acme/shop --title "Export button does nothing" triage <file>` gives `message` `$triage --here the export button does nothing when I click it`, model `claude-opus-5-6`, effort `medium`. Launch, and say `Export button does nothing → [Export button does nothing](t3-thread://v1/…) · /triage · claude-opus-5-6 medium (default) · my guess: broken today`, then `Archiving this chat.` Stop.

**User:** `/run-in-t3 triage that bug, and ship 3388`; this chat saw `pnpm test export` fail, and #3388 is `size/S` and `difficulty/easy`.

One text and one issue, and no question: one batch. The file says what fails and where, then `- Proven: the export test fails on createdAt. pnpm test export printed 1718000000000` and `- Suspected: src/orders/export.ts:57 skips formatDate. Read, not run`. `kickoff.sh text` gives the `/triage` line, `kickoff.sh thread acme/shop ship 3388` the other. Two launches, two report lines; the text's reason is `you named it`. With #3388 unlabeled, the `/triage` thread starts and is reported first, with `Kept open: #3388 waits for your yes` last, then the Proposal for #3388 waits for a yes.

**User:** `/run-in-t3 do the CSV change we agreed on`, after a chat that settled it with no issue.

It passes the readiness gate, so the guess is `ship`. The file holds what the chat agreed on, with each done line. The code it touches gives `S: about 20 lines, 2 files` and `easy`: `kickoff.sh text acme/shop --title "Export orders as CSV" --size S --difficulty easy ship <file>` gives `gemini-4-neon` at `medium`, with fallback `claude-opus-5-6` at `medium`. The reason is `my guess: decided, size S`. Nothing is left after the talk, so the report ends `Settling this chat.`.

**User:** `/run-in-t3 something is off`

Too vague to act on. Ask `What do you see, and where?` Start nothing.
