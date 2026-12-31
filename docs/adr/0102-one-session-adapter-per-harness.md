---
status: supersedes ADR-0016; supersedes ADR-0037; supersedes ADR-0072; supersedes ADR-0098
---

# One session adapter per harness, and one call finds every session

Each harness has one folder, `core/sessions/<harness>/`, whose adapter gives `find(scope, query)` and `extract(path, options)`. Both run in the adapter module's process, and the finders and extractors have no command line of their own. When they had one, each harness needed a translate step, which lost options and kept the same default in three places. A new harness is a new folder, and skill text names no harness.

Skills find past sessions through one command, `core/sessions/find_all.py`. It runs each installed adapter's find once. It also reports which harnesses are installed and any harness data that has no adapter, so no harness is skipped unseen. The adapters share one scope, one row shape, and one default for the length of a tool result, all in `core/sessions/adapter_lib.py`. A harness leaves out an extract option its log has no use for.

We turned down letting the agent work out each log format at run time. It is slow, untested, and wrong in new ways each run.
