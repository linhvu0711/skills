# A guess on an issue waits for a yes, and plain text starts at once

An issue with nothing that picks its step gets a Proposal, and no thread starts until the user says yes. run-in-t3 starts plain text on its guess with no wait. The two differ on purpose: the user typed the text a moment ago and reads the report, so they stop a wrong guess early, and a wait would cost a reply on every start.

For issues we turned down starting at once when the guess is cheap, as for triage or grill. "Sure" is a judgment that would differ between issues that look alike. We also turned down one rule in run-in-t3 and another in the orchestrator.
