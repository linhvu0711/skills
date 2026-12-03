# The agent finds review tools on the PR

ready-pr keeps no list of review tool names. One watch script prints every new sign on the PR, and the agent decides which signs come from a review tool and when each tool is done for the last push. A fixed list missed new tools, such as Codex, which shows its state only in a comment it edits. Saved scripts for each tool were turned down too: a stale one does not fail, it reports wrong, for example it waits forever or says done too early.
