---
status: amends ADR-0016; superseded by ADR-0102
---

# A session extractor has no command line of its own

Each harness adapter gives `extract(path, options)`, as it gives `find`, and both run in the adapter module's process. ADR-0072 took the finders' command lines away once the one-tool skills were archived. The extractors kept theirs, so the adapter module started each one as a second process, and a translate step dropped the flags a harness lacked. The `--max-result-chars` default then sat in three places, 300 in the adapter module and 500 in two extractors. So we removed the extractors' command lines and the `extractor` and `extract_flags` parts of the harness record. The one default is the adapter module's 300. A harness that has no use for an option, as Codex has no compaction summary, leaves it out in its own `extract`.
