#!/usr/bin/env bash
# Render a shared handoff template for one executor.
#
#   render.sh <devin|cursor|local> <rules|pr-rules|prompt>
#
# The templates in this directory are shared by /build-in-cloud and /build-and-prove.
# `pr-rules` is the part of the rules about the PR, for a cloud executor; for
# local it prints nothing, since /make-pr opens that PR. A
# block between `<!-- devin -->` and `<!-- /devin -->` (or `cursor`, or
# `local`) is kept only for that executor; a block between
# `<!-- cloud -->` and `<!-- /cloud -->` is kept for devin and cursor and
# dropped for local. Blocks nest. A close marker that does not close the
# last open block of its name stops the render. The marker lines go. A line that starts
# with `<!-- template` is a note for editors and goes. A line
# `<!-- include <path> -->` is replaced by that file, path relative to
# this directory; its `<!-- template` lines go too.
# `{{app}}`, `{{me}}`, `{{session}}`, `{{here}}`, and `{{caller}}` are
# words that differ per executor; see the case below. Only cloud blocks
# hold `{{app}}`, so local has no word for it. `{{skills}}` is the
# absolute path of the skills folder, for a rendered prompt that is read
# outside any skill folder.
set -euo pipefail

ex=${1:-}; f=${2:-}
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
skills=$(cd "$dir/../../skills" && pwd -P)
. "$dir/../die.sh"
usage="usage: render.sh <devin|cursor|local> <rules|pr-rules|prompt>"
case "$ex" in devin|cursor|local) ;; *) die_usage "$usage" ;; esac
case "$f" in rules|pr-rules|prompt) ;; *) die_usage "$usage" ;; esac

case "$ex" in
  devin)  app=Devin;       session=session; here="in the session";      caller=/build-in-cloud ;;
  cursor) app=Cursor;      session=run;     here="in your reply";       caller=/build-in-cloud ;;
  local)  session=session; here="in your last message"; caller=/build-and-prove ;;
esac

awk -v ex="$ex" -v dir="$dir" '
  function keep(m) { return (m == ex) || (m == "cloud" && ex != "local") }
  function anyskip(  i) { for (i = 1; i <= n; i++) if (s[i]) return 1; return 0 }
  /^<!-- (devin|cursor|local|cloud) -->$/  { n++; s[n] = !keep($2); m[n] = $2; skip = anyskip(); next }
  /^<!-- \/(devin|cursor|local|cloud) -->$/ {
    name = substr($2, 2)
    if (n == 0 || m[n] != name) {
      printf "stop: %s:%d: <!-- /%s --> closes no open <!-- %s --> block\n", FILENAME, FNR, name, name > "/dev/stderr"
      bad = 1; exit 1
    }
    n--; skip = anyskip(); next
  }
  /^<!-- template/             { next }
  /^<!-- include .* -->$/      { if (!skip) { f = dir "/" $3; while ((getline l < f) > 0) if (l !~ /^<!-- template/) print l; close(f) } next }
  !skip                         { print }
  END                           { if (bad) exit 1 }
' "$dir/$f.md" \
| sed -e "s/{{app}}/${app:-}/g" -e "s/{{me}}/$ex/g" -e "s/{{session}}/$session/g" -e "s/{{here}}/$here/g" -e "s#{{caller}}#$caller#g" -e "s#{{skills}}#$skills#g"
