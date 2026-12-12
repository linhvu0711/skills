# review-pr splits the logic and standards axes by rules

review-pr can start several logic reviewers and several standards reviewers, and the main agent picks how many from the diff and the rules, with no cap. Each reviewer reads the whole diff and checks its own share of the checks or rules, so a finding that spans files, such as a broken caller or Two Ways, still shows. Scope keeps one reviewer, since only a view of the whole task and diff finds a task line with no hunk.

We considered splitting by files, which costs less on a huge diff but misses findings that span files, and a cap on reviewers, which bounds the cost across /ready-pr rounds but takes the call from the main agent.
