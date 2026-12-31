# Labels live on this computer, not on GitHub

Many repos we file into belong to someone else. With read access GitHub refuses label writes, and our labels on another team's issues are noise for its maintainers. So skills write and read labels only in the Label store on this computer, and never set a default assignee. Using the store only where GitHub refuses would make every read and write check which place applies, and every test run twice. The cost: GitHub shows none of these labels, and a cloud run writes none, so the finish step on this computer writes them.
