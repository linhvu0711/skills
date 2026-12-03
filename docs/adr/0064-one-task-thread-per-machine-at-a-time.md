# One task thread per machine at a time

Two task threads that run at the same time on one machine fight over the browser and over the user. So orchestrate gives the turn to one task issue at a time on each machine. A run holds the turn while its task thread is pending or started. When no run holds the turn, a running run of any repo can take it. A paused or stopped run has no watcher to free its turn, so only the hold of a running run counts.
