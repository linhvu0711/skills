---
status: superseded by ADR-0100
---

# A second model checks design on the plan

A second model checks the design of a change on its plan, before the build. ready-pr adds no design read of the built code, and a design fault that review-pr finds stays a nit. We traced 19 design finds on main to their pull requests. In none did the code differ from its plan, so a design fault starts in the plan, and the plan is the cheapest place to stop it. We considered a design read in ready-pr and a higher severity in review-pr. We rejected both, because each reads the code after the plan has set its shape.
