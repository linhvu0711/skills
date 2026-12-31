---
status: amended by ADR-0037; amended by ADR-0072; amended by ADR-0098; superseded by ADR-0102
---

# Retro finds harnesses through their adapters, not a fixed list

Each harness has one adapter in `shared/sessions/<harness>/` with `probe`, `find`, and `extract`. Retro asks every adapter's `probe` whether it holds sessions for this repo and reads those that do. It also reports harness data it finds that has no adapter. The skill text names no harness, so adding one is adding a folder. Letting the agent work out each format at run time was dropped: it is slow, untested, and wrong in new ways each run. Recall and why find sessions the same way. The one-tool skills (find-cc-session, load-cc-session, find-co-session, load-co-session) call their tool's scripts directly, because an adapter would only pass their options on.
