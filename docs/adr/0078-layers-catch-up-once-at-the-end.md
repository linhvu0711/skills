# Layers catch up once at the end

A fix in a Layer leaves every Layer above it on an old base. Moving those Layers at each fix, or each time a Layer turns ready, runs CI and review again on PRs whose own diff did not change. So the Layers above do not move during the Run. When every Layer's own loop is done, the orchestrator runs one Catch-up pass. Bottom up, each Layer that is behind moves onto the Layer below it, and the bottom one onto the base branch's new tip, with one last check run each.

A Layer catches up sooner only when it clashes with the change below it. A clash or a red last run in the pass goes to the thread that owns the Layer, and the pass waits there.
