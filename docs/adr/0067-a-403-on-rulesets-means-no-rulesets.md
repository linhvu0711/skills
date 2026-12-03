# A 403 on rulesets means no rulesets

ready.sh reads a branch's required checks from branch protection and from rulesets. A private repo on a free plan cannot have rulesets, and GitHub answers the rulesets call with a 403 that says "make this repository public to enable this feature", not with an empty list. So ready.sh reads that 403 as no rulesets. GitHub gives no error code for this case, so ready.sh matches the text. Any other error from the call stops ready.sh. If GitHub changes the text, ready.sh stops on that repo with the error, and nothing reads as ready by mistake.
