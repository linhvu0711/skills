# The orchestrator only starts threads

The orchestrator does not retry, fix, or answer a thread it started. Most skills ask the user questions along the way, so an orchestrator that drove those threads would answer for the user, stall on the questions, or act in a thread the user is working in. We designed retries after a crash and dropped them for this reason.

It does four things more, because each one needs no answer from the user:

- It sends ready-pr to a thread whose PR has conflicts, once that thread's turn has ended. One merged PR often breaks the others, and that thread holds the context of the fix. A bare conflict fix would leave the checks unrun.
- It settles a finished grill or triage thread. It never settles a ship or ready-pr thread, whose PR the user still reviews.
- It closes an epic whose sub-issues are all closed, but none outside the Run, since the Run never read it.
- In a ship-stack Run it judges whether a new issue joins the Stack. A fixed rule by kind of issue cannot tell a flaw the Run made from a new idea, and asking the user stops the Run at every issue.
