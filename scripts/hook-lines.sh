#!/usr/bin/env bash
# hook-lines.sh: the one reader of a hook's hook lines. link.sh asks it for
# the entries to write into each harness.
#
#   hook-lines.sh list < hooks/<name>.sh
#
# A hook line sits in the comment block at the top of a hook, line 1 and each
# next line that starts with #, and says when one harness runs the hook:
#
#   # hook: <harness> <event> [<match>] [timeout=<seconds>]
#
# A third field that starts with timeout= is the time limit, which is 5 when
# the line names none. A hook line after the top block is not read.
#
# list: one `<harness><TAB><event><TAB><match><TAB><timeout>` line per hook
# line, the match empty when the line has none. Exit 0.
# Any other command line: its usage on stderr, exit 64.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$here/../core/die.sh"

usage='usage: hook-lines.sh list < hook'
[ $# -eq 1 ] && [ "$1" = list ] || die_usage "$usage"

awk '
  !/^#/ { exit }
  $1 == "#" && $2 == "hook:" {
    match_ = ""; timeout = 5
    for (i = 5; i <= NF && i <= 6; i++) {
      if ($i ~ /^timeout=/) timeout = substr($i, 9)
      else match_ = $i
    }
    printf "%s\t%s\t%s\t%s\n", $3, $4, match_, timeout
  }
'
