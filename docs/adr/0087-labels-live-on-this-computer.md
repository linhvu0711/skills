---
status: amends ADR-0013; amends ADR-0046; amends ADR-0082
---

# Labels live on this computer, not on GitHub

Skills keep each issue's labels (seed, bug, size, difficulty, priority, ready-to-build, manual, waiting) in the Label store on this computer. They never write a label or a default assignee to GitHub, and they read labels only from the store. The first time a skill touches a repo, it copies our labels from GitHub once. Once a day, a sweep drops the repo's closed issues from the store.

Many repos we file into belong to someone else. With read access, GitHub refuses label writes, and our labels on another team's issues are noise for its maintainers. Using the store only where GitHub refuses would make every read and write check which place applies, and every test would run twice. We gave up GitHub's view of these labels. Instead, the user asks an agent to show or change them. The store lives on one computer, so a cloud run writes no labels, and the finish step on this computer writes them. This amends ADR 0082, where the user saw and changed Difficulty on the issue, and ADRs 0013 and 0046, where the Proposal answer went to the issue as a label.
