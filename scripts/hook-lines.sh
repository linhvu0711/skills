#!/usr/bin/env bash
# hook-lines.sh: the one reader of a hook's hook lines. check.sh asks it for
# a hook's problems; link.sh asks it for the entries to write into each
# harness.
#
#   hook-lines.sh check < hooks/<name>.sh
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
# The events each harness names in its hook docs, on 2026-12-02:
# claude code.claude.com/docs/en/hooks, codex learn.chatgpt.com/docs/hooks,
# antigravity antigravity.google/docs/hooks.
#
# check: one `<line>: <problem>` line per problem on stdout, nothing for a
# good hook: no hook line, an unknown harness or event, or a line in a bad
# form. Exit 0.
# list: one `<harness><TAB><event><TAB><match><TAB><timeout>` line per hook
# line, the match empty when the line has none. Exit 0.
# Any other command line: its usage on stderr, exit 64.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$here/../core/die.sh"

usage='usage: hook-lines.sh <check|list> < hook'
[ $# -eq 1 ] || die_usage "$usage"
case "$1" in check|list) ;; *) die_usage "$usage" ;; esac

claude='SessionStart Setup UserPromptSubmit UserPromptExpansion PreSkillShellCommand PreToolUse PermissionRequest PermissionDenied PostToolUse PostToolUseFailure PostToolBatch Notification MessageDisplay SubagentStart SubagentStop TaskCreated TaskCompleted Stop StopFailure TeammateIdle InstructionsLoaded ConfigChange CwdChanged DirectoryAdded FileChanged WorktreeCreate WorktreeRemove PreCompact PostCompact PreModelSwitch PostModelSwitch Elicitation ElicitationResult SessionEnd'
codex='PreToolUse PermissionRequest PostToolUse PreCompact PostCompact UserPromptSubmit SubagentStart SubagentStop Stop PreModelRequest PostModelRequest Interrupt SessionStart SessionEnd'
antigravity='SessionStart PreToolUse PostToolUse PreInvocation PostInvocation Stop'

if [ "$1" = check ]; then
  awk -v claude="$claude" -v codex="$codex" -v antigravity="$antigravity" '
    BEGIN {
      events["claude"] = claude; events["codex"] = codex; events["antigravity"] = antigravity
      for (h in events) { n = split(events[h], e, " "); for (i = 1; i <= n; i++) known[h, e[i]] = 1 }
    }
    !/^#/ { exit }
    $1 == "#" && $2 == "hook:" {
      lines++
      if (!($3 in events)) { print NR ": unknown harness " $3; next }
      if (NF < 4 || NF > 6) { print NR ": bad hook line"; next }
      if (!(($3, $4) in known)) { print NR ": unknown event " $4 " for " $3; next }
      seen_match = 0; seen_timeout = 0
      for (i = 5; i <= NF; i++) {
        if ($i ~ /^timeout=/) { if (seen_timeout++ || $i !~ /^timeout=[0-9]+$/) { print NR ": bad hook line"; next } }
        else if (seen_match++ || seen_timeout) { print NR ": bad hook line"; next }
      }
    }
    END { if (!lines) print "1: no hook line" }
  '
  exit 0
fi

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
