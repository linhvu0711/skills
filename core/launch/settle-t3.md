# Settle or archive the old T3 thread

Shared by every skill that hands work off to a new T3 Code thread and ends in the old one. Run this only after the new thread or threads started; a run that stays in this thread never runs it.

Close this chat when nothing is left in it. Judge by reading the chat; no fixed words. Work that moved to the new thread does not count as something left here. Something is left when any of these holds:

- No new thread started, or one the user asked for failed to start.
- A question or a choice still waits for the user. An optional offer the user passed over, as "want me to also...?", does not count.
- An issue or text in the report needs something from the user: `a task for you`, `close it`, or `cut it with /file-epic`. One the user skipped does not count.
- The chat has unfinished work: something else the user asked for, edits this chat made and did not commit, this chat's own PR that is not merged, or a background job.
- The user said to keep the chat open, or you cannot tell whether anything is left.

Nothing left, and this chat held only the command and its move: call `t3_thread_organize` with `action: archive` and no `threadId`, now, before the report. T3 archives this thread when the turn ends, so the report still shows. The report's last line is `Archiving this chat.`

Nothing left, and this chat held a talk, decisions, or other work (or you cannot tell): call `t3_thread_organize` with `action: settle` and no `threadId`, now, before the report. T3 settles this thread when the turn ends, so the report still shows. The report's last line is `Settling this chat.`

Something left, or either call fails: leave this thread open, and the last line is `Kept open: <why>`, as `Kept open: PR #80 is not merged`. Any thread that started keeps running either way.
