# A repo holds several live Runs

A repo could hold one live Run, and every command found that Run by the repo. The user runs more than one set in a repo at a time, so a repo now holds any number of live Runs. A command acts on the Run led by the thread it is said in, and a thread that leads no Run gets one stop line. An issue named in two Runs goes to the Run that took it first, and the other Run shows it as held.

We turned down two other rules for a shared issue. Refusing a Run that overlaps another does not cover an issue that joins both Runs later, so it would need the owner rule as well. Letting the newest Run take the issue has two threads build it, and throws the first one's work away.
