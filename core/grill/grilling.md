# Grilling

Interview the user relentlessly until you reach a shared understanding. Map the work as a **design tree**, where every decision branches into the decisions that hang off it.

Keep the tree and its **frontier** in your head. The frontier is every decision whose prerequisites are already settled: the questions you can ask now without guessing at answers you have not heard yet. Ask it **one question per message**. Each message is one decision, the context to pick fast, the real options, your pick first. Then wait.

Format a question like so:

```
❓ **<question title>**

<two to four short sentences in plain words: what the problem is and why it matters, with one small example when the idea is not obvious>

✅ A. <option> — my pick: <why in a few words>

B. <option>

C. <option>

Seen: `<file:line>`, `<file:line>`
```

The context and the options are plain words, written for someone who has not read the code. Name each thing by what it does, and the first time an inside name must appear (a role, a rule, a skill, an issue number), say in a few words what it is. Every `file:line`, path, and code name the question rests on goes on the last line, `Seen:`, so the user can check it there. A question that rests on no code fact has no `Seen:` line.

Options sit on their own lines, labelled A, B, C, D, as many as there are real ways, with a blank line between two option lines, since Markdown joins lines that touch into one paragraph. Two is the usual case, four is the ceiling. Your pick is always A, and line A starts with the ✅ emoji and ends with `— my pick:` and the reason, so the pick stands out at a glance. Lines B, C, D carry no emoji.

### Picture

Draw each question before you ask it: an HTML page that shows its options side by side, so the user picks by looking. Each option is one panel, labelled A, B, C as in the text, with A marked as your pick. A panel shows what the user gets under that option, with one real example: the screen they see, the data that moves, the steps that run. Marks that carry a meaning get a key. Skip the picture only when it would repeat the words, such as a yes or no on a list already in the chat.

Write the page outside every checkout, in the session's scratch folder or a temp folder, starting with `<!doctype html>`, so no tree the run must keep clean picks it up. Each question gets its own file, named for it, as `same-shirt.html`, since a browser that reopens a path it already shows can keep the old page. Then show it where the user is, by the first case that holds:

- The host has a tool that draws HTML in the chat, such as T3 Code's `html_preview` and `html_render`: the page shows where the tool runs, above the reply. So first send the head of the message with the host's tool that shows a message mid-turn, such as T3 Code's `send_to_user`: the `Got it:` line when there is one, the question title, and its context lines. Then check the page with `html_preview` and show it with `html_render`. The reply ends with the option lines and the `Seen:` line, so the options sit under the picture, next to where the user answers.
- `command -v open xdg-open` finds one: open the page in the user's browser with it, and say in one line that it is open.
- Neither: no picture, the text question alone.

The text question stays whole: the settled list and the docs are drawn from it. The picture carries the example, so the context lines can leave theirs out.

### Your pick

Pick what a careful senior engineer would ship: the option with the cleanest architecture and code, correct, easy to change later, and good for the user. Judge on those four alone; speed of writing is no weight. Ask where the logic belongs, and whether the option also covers the similar cases you found. A reason like "smallest diff", "one file", or "matches nearby code" is a shortcut talking; look again.

Right-sized is part of clean: the pick adds no layer, abstraction, or config the work does not need.

When a quicker fix is a real option, it goes on a lower line, labelled `(quick fix)`, with what it costs later.

Each answer reshapes the tree. Settled decisions push the frontier outward and unblock the questions that depended on them. Recompute the frontier and ask the next question. A question waits only when its answer truly depends on one still open. When it could go either way, ask it now as a conditional ("if the last answer is A, then ..."). Every branch gets asked; one more question is cheaper than a branch left silent.

Keep a running list of settled decisions to yourself, so the summary at the end is one paste. A message after an answer opens with one line, `Got it: <the pick, in a few words>`, then the next question with its picture, so the user sees their answer land before the next ask.

Finding facts is your job; the decisions are the user's. `../subagents/facts.md` says how to fetch facts and how a running fetch fits into the frontier.

## Branches that are always in the tree

Most of the tree comes from the work. A few branches are missed by reflex, and a later stage needs each of them, so these rows are always in the tree: each one is settled, or you say "not applicable" out loud.

| Grill must settle | Who needs it |
|---|---|
| Who does what, and what they see at the end | `file-issue` What to build |
| The done list: one observable outcome per line | `file-issue` Done when |
| The five unhappy states for each user action, per `../github/issue-rules.md` § Unhappy paths. Each one settled, or named as out | `file-issue` Done when and Scope Out |
| What is near but out | `file-issue` Scope Out |
| Files, seams, schema or API change, migrations, packages touched | `file-issue` size; `file-epic` cutting |
| For work over one ticket: what gates what | `file-epic` phases and edges |
| Terms | `CONTEXT.md`, per `../../skills/grill/references/domain-modeling.md` |

Bugs and slow things are not grilled from scratch. `/triage` finds the cause first and says whether a grill is needed. When it is, the tree starts from the open decision it named.

## Done

The session is done when the frontier is empty, every branch of the design tree visited, nothing left silently assumed, and every row above holds for each ticket-sized piece of the work. That last test is the `file-issue` readiness gate and the `file-epic` facts step; when it holds, those skills do not fail. Ask the user to confirm you have reached a shared understanding, then stop. Act on the plan only after that confirmation.
