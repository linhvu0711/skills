---
status: amends ADR-0086; amended by ADR-0093
---

# A thread that fails at the start is archived

When a new thread's first turn fails at once and the shared launch steps start the same work on the fallback model, they archive the failed thread. ADR 0086 had them settle it. Every other thread a skill is done with is still settled, and no skill deletes one.

The failed thread holds no work, and its replacement has the same title. Settled, it still shows in search, and a message sent to it by mistake reopens it and can start the same ticket twice. Archived, it leaves search and refuses messages, and the user can unarchive it. An archive that fails does not stop the replacement: the launch note says the old thread was not archived.

We considered settling here too, so one rule covers every thread. The other threads hold decisions or work the user may search for or reply to, and this one holds neither. We also considered deleting it, but that cannot be undone, saves almost no space, and T3 gives agents no tool for it.
