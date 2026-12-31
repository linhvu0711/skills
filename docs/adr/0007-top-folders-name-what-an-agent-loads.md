# The owner's rules and hooks live in this public repo

The rules and hooks of one person's machine look out of place in a public skills repo. They stay here so that git tracks every file an agent loads in one place and one script installs all of them. A second, private repo would need a second link setup. A `machine/` folder would split the hooks over two folders, since the subagent gate is a hook too.
