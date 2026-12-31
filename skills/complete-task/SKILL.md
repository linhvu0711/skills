---
name: complete-task
description: "Do one task issue, an issue with the `manual` label whose work lives in a platform outside the repo, in the user's own browser and Mac apps with use-mac. The user does only their own steps: a password, a passkey or 2FA check, a payment, a system permission pop-up, moving a secret. Use when the user types /complete-task with a task issue."
disable-model-invocation: true
---

Paths in this skill are relative to its real folder: the one that holds this `SKILL.md`, after links are followed, as `realpath` prints it. Before you run or read one of them, put that real folder's absolute path in front of it.

# Complete task

Do a task issue for the user, so they do the least: only their own steps, each one written out. You do all the rest.

Input: `[--ready] [--here] <issue number or URL>`, the two flags in either order. `--here` keeps this chat's model (§ Model). The repo is the URL's, or this checkout's (`gh repo view --json nameWithOwner`).

## Model

First, before you read anything else, follow `../../core/launch/move-chat.md` with the skill `complete-task`. In T3 it can move this chat to the model of this job and end the turn; the job then starts again by itself, with `--here`.

## Your step

A **your step** is a step only the user can do: a password, a passkey or 2FA check, a payment, a system permission pop-up, or moving a secret (§ Secret). Hand it over as numbered steps, one action each, that name the window or tab by its title, the field or button, and the word to send back. Then wait for that word.

```
Your step, in the Brave window "Cloudflare | Sign in":
1. Click "Log in with passkey".
2. Touch the fingerprint sensor.
3. Send done here.
```

## Ask first

A step that cannot be undone and touches a thing this run did not make, such as deleting a project that was there before, rotating a live key, or changing DNS on a live domain. Send one message: what you will do, why, that it cannot be undone, and last `Send go to do it.` Then wait for `go`.

Every other step written in the issue counts as the user's go. It is the yes that use-mac § Guardrails asks for. A thing this run made, you may change or delete.

## Secret

You read names, never values. While a page shows a secret, take no snapshot, no screenshot, and no page text from it, such as `ardia browse snapshot` or `read`.

1. Open the page that shows the secret in your window, and the place it goes with its name filled in. The issue's Hand back says the names. When it names no place, ask one question with your pick, such as `Save X_CLIENT_SECRET as a repo secret? (my pick)`.
2. Give a your step: copy from the one tab, paste in the other, save, send `done`.
3. Prove it by its name alone, with a command that prints names only, such as `gh secret list`.

## Steps

1. **Read.** `gh issue view <n> --repo <owner/repo> --json number,title,body,comments,state`, and its labels from the Label store, `python3 ../../core/github/label_store.py show <owner/repo> <n>`. A closed issue, or one with no `manual` label: say which, and stop with nothing changed.
2. **Sort.** List each step from `## Steps`. Mark each one: yours to do, a your step, or ask first. With no steps, work them out from `## What to build` and `## Done when`; when that still leaves a doubt, ask one question with your pick.
3. **Show.** Post the task in this shape, each line from the issue:

   ```
   Ready: #16 Create the X developer app for sign-in.
   What: an X developer app, so sign-in (#5) can use it.
   Where: developer.x.com, the Perch account.
   Your steps: log in with 2FA, copy X_CLIENT_SECRET into the repo secrets.
   Have near you: the X login, your phone for 2FA.
   About 15 minutes, then X reviews the app (about 3 days).
   Send go when you are free.
   ```

   What is the body's `## What to build` in a few words: the thing that will exist, and the code issue that needs it. Where is its **Where:** line, Have near you its **Bring:** line, and Your steps the your steps from step 2. The time is your guess of the whole run, then its **Lead time:** when that is not `none`. With `--ready`: end the turn. On `go`, read the issue again as step 1 says: unchanged, go on at step 4; changed, go on at step 2. With no `--ready`: start with `Working on` in place of `Ready:`, leave out the last line, and go on at once.
4. **Terminal first.** A step a CLI can do or show with a login it has already (`gh`, `wrangler`, `railway`, `vercel`), do there.
5. **Browser and apps.** The rest through use-mac: § Browser for a web page, which picks how to drive the browser and works in a tab of your own; its loop for a Mac app. Prove each step by reading the page or app again. When a page differs from the issue's steps, do what the page needs for the same result, and keep the difference for the result comment.
6. **Your step and ask first.** As § Your step and § Ask first say, at the point the step comes.
7. **Secret.** As § Secret says.
8. **Wrong path.** As § Wrong path says.
9. **Prove.** Each `## Done when` box, from the platform's page or a CLI, by a check you ran in this run.
10. **Close out.**
    - One result comment on the issue: what exists now and where, each Done when box with its proof, each difference from the steps, and what is left. Names only, never a value.
    - Tick each proved box: write the body with `- [ ]` made `- [x]` on those lines to a temp file, then `gh issue edit <n> --repo <owner/repo> --body-file <file>`.
    - Every box proved: `gh issue close <n> --repo <owner/repo>`. Else leave it open; the comment says what is left.
    - Close your browser tab or window as use-mac § Browser says, quit the apps you opened, and delete your screenshots and temp files.
    - A bug in the code seen on the way: log it with the capture skill, one line, and go on.
    - Tell the user in a few lines: done, or what is left.

## Wrong path

- **A step fails.** Try it once more when that is safe: a read, a page load, a form that saved nothing. Else stop, and give the user numbered steps for what is left, with what you saw.
- **A long wait**, such as an app review or a DNS change that takes hours. Comment `Waiting for <what>, about <time>. Say resume #<n> to the orchestrator when it is over.`, then `python3 ../../core/github/label_store.py add <owner/repo> <n> waiting`. Then end: the task turn moves on to the next task.
- **No reach to the browser.** A script error about JavaScript from Apple Events, or an Automation pop-up. Give a your step that turns it on: in Brave, View > Developer > Allow JavaScript from Apple Events; for the pop-up, OK, or System Settings > Privacy & Security > Automation, then your terminal app, then the browser. With Ardia, `ardia browse` exits 2 when it cannot reach Ardia: give a your step from its message, such as opening Ardia.
- **No rights.** Name the account you are in and the right it lacks, such as `signed in as <account>, which is not an owner of the Cloudflare account`, and give a your step to switch accounts or get the right.
