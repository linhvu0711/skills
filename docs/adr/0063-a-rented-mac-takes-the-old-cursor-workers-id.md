---
status: amends ADR-0047
---

# A rented Mac takes the old Cursor worker's ID

Cursor sends an agent's runs to the worker ID that the agent first ran on, not to the worker's name. Its CLI has no flag to choose that ID. A run sent while no worker runs ends as an error in about 20 seconds and does not wait. We proved this on 2026-11-02. So mac.sh keeps each worker's ID in its row in ~/.config/build-in-cloud/cursor-macs.tsv. Before the worker on a new Mac starts, mac.sh writes that ID into Cursor's own ~/.cursor/agent-cli-state.json. The new Mac takes the old worker's place, and the agent keeps its memory. Cursor's dashboard secrets never reach a worker, so the worker's own environment carries GH_TOKEN. A row names a new Mac when the send works, or when a send fails and its give-back fails too. A return reads the row before it checks the run, so it never gives back a Mac that a renew rented for the next run. A rented Mac lives at most 4 hours, so a Mac that no one gives back still ends.
