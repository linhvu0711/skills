# Examples

**User:** `/capture p2: ...`, followed by `the settings page re-fetches the whole user object on every tab switch`.

Title: `[seed] Settings page re-fetches user object on every tab switch`. Labels: `seed`, `p2`. Body `## Seed`: their sentence. `## Context`: only if a file path was already named in the chat. Done.

**User:** "park this: we could let users export their data as CSV"

No priority given. Do not ask. File it with the `seed` label only. Title: `[seed] Export user data as CSV`. Labels: `seed`.

**User:** "capture this, urgent: the nightly job silently skips rows with a null email"

"Silently skips" is behaviour that is wrong today: a bug. Title: `[bug] Nightly job skips rows with null email`. Labels: `bug` and `p0`. Body `## Bug`: `Seen:` their sentence; no `Expected:` line, they did not say. `## Repro`: `Not known yet.`, the chat ran nothing.

**User:** `/capture bug: the post modal shows ready while a media file is missing; the server rejects the publish`

Title: `[bug] Post modal shows ready while a media file is missing`. Labels: `bug`. Body `## Bug`: `Seen:` the modal shows ready while a media file is missing; `Expected:` the server rejects the publish, so the modal should not say ready. `## Context`: a permalink only if the chat named the file and line.

**User:** `/capture this` after a chat that ran a command on a test VM ten times, saw it hang 2 times with no error, took a screenshot of the stuck screen into a scratch folder, and suspects the wrapper script.

A bug. `## Repro`: the environment line, the commands from the chat with the VM ID replaced by `"$id"` from the create command, the hang described as seen, and `2 of 10 runs`. The screenshot is copied next to the body, named for what it shows, and attached. `## Context`: a permalink to the wrapper script, an `Open:` line that names it as the suspect, and one `Found while …` line. The scratch path and the VM ID appear nowhere.

**User:** "write the fix ticket for the login bug"

Not this skill. That asks for a real, typed issue: a `fix` through `/file-issue`, which writes what the behaviour must be after the fix. A `[bug]` that already exists is its origin; `/file-issue` rewrites it into the `fix` ticket.
