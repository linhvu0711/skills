# A flaw found from above is repaired on top

A thread that builds an upper Layer can find a flaw in a Layer below it. A fix in the lower Layer puts the change in the PR it belongs to, but every Layer above must then move and run its checks again. So the repair is a new Layer on the Top, and its PR names the PR it repairs. The Stack merges in one go, so the base branch gets the same code either way, and no Layer moves. A fix that comes from a Layer's own checks or review still goes in that Layer.
