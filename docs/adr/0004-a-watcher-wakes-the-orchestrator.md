# A watcher wakes the orchestrator, not a T3 scheduled task

A T3 scheduled task looks like the right tool for the Checks of a Run. But each run of one is a chat turn, and T3 alerts on every turn end, in a snoozed thread too, so the user got an alert every few minutes with nothing to read. So a background process on the user's machine runs each Check with no chat turn, and wakes the thread only when the agent must act. The cost: it dies with the machine, and the user starts it again with `resume`.
