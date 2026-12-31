---
status: replaces "XXL is never a ticket" in ADR-0043; replaces "the ticket stays XL or smaller" in ADR-0071
---

# A ticket is cut by its goal, never by its size

A ticket holds one goal at any Size, XXL too. Work becomes an epic only when its parts can ship on their own. The Router starts a `/ship` thread for an XXL ticket, and the audit skills join finds with no size limit.

We used to send every ticket of 1,000 lines or more to file-epic, and the audit skills kept a joined ticket at XL or smaller. The line count was our test for focus, and it failed both ways. A 1,800-line file move is one goal. Three small features are not. We considered keeping the limit and letting the filer write an exception, but then two rules must agree.
