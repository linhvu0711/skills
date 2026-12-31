---
name: file-issue
description: "Turn the current conversation into one typed, sized GitHub issue an agent can pick up cold. No interview. A raw idea, or a bug seen with no agreed fix, goes to capture instead. Use when the user asks to file the work this chat agreed on as an issue."
---

Paths in this skill are relative to its real folder: the one that holds this `SKILL.md`, after links are followed, as `realpath` prints it. Before you run or read one of them, put that real folder's absolute path in front of it.

Read `../../core/github/issue-rules.md`, the **rules file**, first. This file is the order of operations.

## Steps

1. **Gate.** Apply the readiness gate to what the conversation already holds. Pass: continue. Fail: judge what the chat holds, then take one branch. A caller whose words hold the line `No capture.` takes the Decided branch, whatever the chat holds.
   - **Raw**: nobody has decided what to build, or how a broken thing must behave after the fix: a loose idea, or a bug seen with no agreed fix. And the chat names no origin, per the rules file § Duplicates and seeds. Start the `capture` skill, with the thing in the chat's words. After its `Captured:` line, add one line, `Not a ticket yet: <the gate's first gap>.`, and stop.
   - **Decided**: anything else, such as agreed work with a missing unhappy path, or a thing whose origin issue is named. List the gaps and stop, per the rules file.

2. **Title shape.** Per the rules file § Title. Done when the shape is known.

3. **Type and size.** Pick the type from the table. Size: the estimate line, per the rules file § Size. When a size fact is unknown, run the one lookup round, then decide. When the ticket looks XS or S, the same round also fetches what its Steps need. Work whose parts can ship on their own, each with its own goal: give the estimate line, say `file-epic` is the tool for it, and stop. Nothing is created. Focused work is one ticket at any size, XXL too. Difficulty: per the rules file § Difficulty, from the facts this step holds. `task`: no size and no Difficulty, and the round reads the platform's docs instead.

4. **Duplicate check.** Two searches, open then closed, in the issue's repo, per the rules file § Duplicates and seeds. Same open work, not a seed: show it, stop. Origin found: remember its number, and whether it is a bug or a seed. A closed match goes on the Related line.

5. **Write.** Title per the title rule. Body per the template, with the type variant when it applies. Every Done-when line is observable from outside the code. For `feat` and `fix`, walk the five states of the rules file § Unhappy paths. XS and S get Steps when they can be written, per the rules file § Size. `task`: body per the rules file § Task body, Steps always. Doc text the chat agreed on (a glossary entry, an ADR) goes under `## Docs to write`, word for word, per the rules file.

6. **Create.** Origin bug or seed: rewrite it instead, per the rules file § Origin bug or § Origin seed, with the same labels and `--repo`. Nothing new is created, and nothing is closed. Otherwise:

   ```bash
   gh issue create --repo owner/repo --title "<title>" --body-file "$f" [--assignee <login>] [--type <Name>]
   python3 ../../core/github/label_store.py set owner/repo <n> type/<type> size/<X> difficulty/<level> [ready-to-build] [p<N>]
   ```

   `<n>` is the number at the end of the URL `gh` prints. `--assignee <login>` only when the user named someone, per the rules file § Assignee. `ready-to-build` goes on every code ticket that has Steps. A `task` gets `manual` and no other label. A store write that fails: per the rules file § Labels.

   An assignee failure: per the rules file § Assignee, Check first and Never twice. Any other failure: show the error, stop.

7. **Report.** One line: the URL, also put on the clipboard, then the estimate line, the Difficulty, and the type, as `https://github.com/acme/shop/issues/42 · M: about 60 lines, 3 files · medium · feat`.

## Examples

Sample runs of each case: `references/examples.md`. Read it when a step here is unclear.
