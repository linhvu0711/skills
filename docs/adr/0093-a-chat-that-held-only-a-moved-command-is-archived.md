---
status: amends ADR-0090
---

# A chat that held only a moved command is archived

When a skill moves a command to a new T3 thread and nothing is left in the old chat, the shared close rule (`core/launch/settle-t3.md`) archives the old chat with `t3_thread_organize` (`action: archive`) if it held only the command and its move. When the old chat held a talk, decisions, or other work (or the agent cannot tell), it still settles the chat (`action: settle`). ADR 0090 had every thread other than a failed start settled.

A chat that held only the moved command holds nothing to keep. Settled, it still shows in search, and a message sent to it by mistake reopens it and can start the same ticket twice. Archived, it leaves search and refuses messages, and the user can unarchive it. A chat that held a talk or decisions is different: the new thread gets only the issue or a brief, so the old chat is the only full record of the reasons, and the user may search for it or reply to it. When an archive call fails, the old chat stays open with `Kept open: <why>`, and any new thread keeps running.

We considered settling every moved chat as before, so every chat follows one rule. That leaves empty shells in search and risks reopening a ticket twice. We also considered archiving every moved chat, even after a talk, but that hides the discussion behind an unarchive step.
