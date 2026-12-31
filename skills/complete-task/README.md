# complete-task

Does a task issue for you: work in a platform outside the repo, such as making an account, a key, a bucket, or a DNS record. It works in your own browser and Mac apps through [use-mac](../use-mac/), and you do only the steps that must be yours.

## Use it when

An issue has the `manual` label, and you want the agent to do it. Type `/complete-task #16` (`$complete-task #16` in Codex), and the agent says what the task is, then starts at once. [run-in-t3](../run-in-t3/) starts it the same way. [ship-set](../ship-set/) starts it as `/complete-task --ready #16`: the thread posts the same message, ending `Send go when you are free.`, and waits for your `go`. Orchestrate runs one task at a time on this Mac.

In T3 Code, typing it moves the chat to the model of this job's tier, [tier 3](../../core/subagents/model-tiers.md), and starts there with no word from you. The chat stays on that model when the job ends. Add `--here`, as in `/complete-task --here #16`, to keep the chat's model.

## What you get

First, one message says what the task is: what will exist at the end, where, which steps are yours, what to have near you, and about how long it takes.

Then the task done, and the issue closed with a result comment and its proved Done-when boxes ticked. A box it cannot prove keeps the issue open, and the comment says what is left.

The agent opens its own browser window and finds its tab by ID, so you keep working in your own tabs. It uses a CLI first when one is signed in already. It stops only for your steps: a password, a passkey or 2FA check, a payment, a system permission pop-up, or moving a secret. Each comes as numbered steps that name the tab, the field, and the word to send back, such as `done`.

It never reads a secret. It opens the page with the secret and the place it goes, with the name filled in; you copy and paste; it checks only that the name is there.

The steps in the issue count as your go. A step that cannot be undone and touches something this run did not make, such as deleting an old project, waits for your `go` first, and its message asks for it.

When a step fails, it tries once more if that is safe, then gives you numbered steps. For a long wait, such as an app review, it comments, adds the `waiting` label in the Label store, and ends, so ship-set moves on; say `resume #16` to ship-set when the wait is over. A bug in the code seen on the way goes to [capture](../capture/).

## Needs

- `gh`, signed in.
- [use-mac](../use-mac/) and its `agent-desktop`.
- Brave, Chrome, or Safari with JavaScript from Apple Events turned on (Brave and Chrome: View > Developer), or Ardia with its own `ardia` skill.

## Fits with

- [file-issue](../file-issue/) and [file-epic](../file-epic/) write task issues with the steps this skill follows.
- [ship-set](../ship-set/) starts it, one task at a time.
- [use-mac](../use-mac/) drives the browser and the apps.
- [capture](../capture/) logs a code bug seen on the way.
