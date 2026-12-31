---
status: amends ADR-0013
---

# The ship-stack orchestrator judges each new issue

In a `ship-set` Run every issue the Run makes joins the Set by itself. A `ship-stack` Run ends as one Stack that merges in one go, so an issue that joins adds a Layer for the reviewer to read and holds the merge until it is built. The orchestrator therefore judges each new issue by one test: does the Stack need it to be right? A piece of the asked work, or a flaw that one of this Run's Layers made, is in. A flaw that was on the base branch before the Run, or a new idea, is out. When the orchestrator cannot tell, it asks the user in one line.

The script hands it the facts it can check: whether the issue is a sub-issue of a Set issue, and whether the lines the issue names sit inside the Stack's own diff. Each decision shows with its reason, and `add #n` or `remove #n` turns it over.

This amends ADR-0013. The orchestrator still builds nothing, but here it reasons about the Set. We turned down a fixed rule by kind of issue, which cannot tell a flaw the Run made from a new idea. We also turned down asking the user each time, which stops the Run at every issue.
