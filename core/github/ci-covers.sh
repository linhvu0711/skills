#!/usr/bin/env bash
# ci-covers.sh: say, per Gate, whether the PR's GitHub CI runs it.
#
#   ci-covers.sh <worktree> <base> -- <command>...
#
# It reads each <worktree>/.github/workflows/*.yml and *.yaml file, the top of
# that folder only as GitHub does, as plain text lines. A workflow covers a
# Gate only when all three hold:
#   - its top-level `on:` names `pull_request`: `on: pull_request`, a list
#     such as `on: [push, pull_request]`, or a `pull_request:` key or
#     `- pull_request` item under `on:`. A `paths:` or `paths-ignore:` list
#     under that key, as a flow list or `- ` items, is read against the files
#     of `git diff --name-only <base>...HEAD`, as GitHub reads a pull
#     request's files: `paths` lets the workflow run when one file matches
#     one of its patterns, `paths-ignore` when one file matches none. A pattern holds only letters,
#     digits, `.`, `_`, `-`, `/`, and `*`: `*` matches no `/`, `**` any run of
#     signs, and `**/` zero or more folders. Any other key under it, such as
#     `branches:`, both lists, a pattern with another sign, or a value on the key's own
#     line, such as `pull_request: {branches: [main]}`, can skip the PR, so
#     the Gate runs here.
#   - the Gate is exactly a run command: the value of a one-line `run:`, or
#     one line, trimmed, of a `run: |` block. A longer command, any other
#     comment, a line of a folded `run: >` block, or a run line with more on
#     it is not the Gate.
#   - neither the job nor the step of that run line has an `if:` line, and
#     no job the run's job waits on through `needs:`, at any depth, has one.
#     A quoted key, as `"if":` or `'if':`, counts like a bare one, for
#     `jobs:`, `steps:`, `needs:`, and `if:`.
#     Any `if:` counts, `if: always()` too: the script does not read what a
#     condition means, and an `if:` can skip the run on the PR. A `needs:`
#     name with no job in the file counts as one that can skip.
# A job in such a pull_request workflow can also name a Gate it covers in a
# standalone YAML comment line inside the job, as `# gate: pnpm test` (exact
# command after `# gate:`, one Gate per line, several markers allowed). That
# Gate counts whatever the job's or step's `if:`, its `needs:`, shards, or
# extra flags, since the repo's owner vouches for it. Text in a block scalar
# (`|` or `>`), outside a job, after other text on a line, or with no command
# does not count.
# When it is not sure, the Gate runs here: no workflows folder, a file it
# cannot read, another CI, a wrapped script.
#
# Prints one line per command, in the order given:
#   ci <workflow file> · <command>     the first such workflow, by file name
#   here · <command>
#
# Exit 0 with those lines. Exit 1: the diff against <base> failed. Exit 64: a
# wrong command line, its usage on stderr.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$here/../die.sh"

usage='usage: ci-covers.sh <worktree> <base> -- <command>...'
[ $# -ge 4 ] && [ -d "$1" ] && [ -n "$2" ] && [ "$3" = -- ] || die_usage "$usage"
wt="$1"; base="$2"; shift 3

# The awk program prints PR, `PR paths`, `PR paths-ignore`, or NOPR first,
# then each run command, one a line. It writes each pattern to the file pf.
# It keeps to POSIX awk, so BSD awk on macOS and mawk on CI read it the same.
prog='
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
# unq(s): s with the quotes taken off a leading key, as "if": or \047if\047:,
# since YAML reads a quoted key the same as a bare one.
function unq(s) {
  if (s ~ /^"[a-z-]+"[ \t]*:/) { sub(/^"/, "", s); sub(/"[ \t]*:/, ":", s) }
  else if (s ~ /^\047[a-z-]+\047[ \t]*:/) { sub(/^\047/, "", s); sub(/\047[ \t]*:/, ":", s) }
  return s
}
function nocomment(s) { sub(/[ \t]+#.*$/, "", s); return s }
# pat(v): v, one pattern, trimmed and out of its one pair of quotes, to pf.
function pat(v) {
  v = trim(v)
  if (v ~ /^".*"$/ || v ~ /^\047.*\047$/) v = substr(v, 2, length(v) - 2)
  print v > pf
}
function indent(s) { match(s, /^ */); return RLENGTH }
function need(j, name) { nd[j, ++nn[j]] = trim(name) }
# needs(j, v): v is one job name or a flow list, as `[a, b]`.
function needs(j, v,   m, i, items) {
  v = trim(v)
  if (v !~ /^\[.*\]$/) { need(j, v); return }
  m = split(substr(v, 2, length(v) - 2), items, ",")
  for (i = 1; i <= m; i++) need(j, items[i])
}
BEGIN { pr = 0; filt = 0; prk = 0; pind = -1; pk = ""; pkind = ""; n = 0; nm = 0; in_on = 0; child = -1; blk = -1; blk_run = 0; injobs = 0; jind = -1; jk = -1; job = 0
  insteps = 0; sind = -1; step = 0; cur = 0; scol = -1 }
{
  sub(/\r$/, "")
  line = $0
  if (blk >= 0) {
    if (line ~ /^[ \t]*$/) next
    if (indent(line) > blk) {
      if (blk_run) { runs[++n] = trim(line); rj[n] = job; rs[n] = cur }
      next
    }
    blk = -1; blk_run = 0
  }
  if (in_on) {
    if (line ~ /^[ \t]*$/ || line ~ /^[ \t]*#/) next
    ind = indent(line)
    if (ind > 0) {
      if (child < 0) child = ind
      if (ind == child) {
        k = trim(line); sub(/^-[ \t]*/, "", k); k = nocomment(k)
        rest = ""; c = index(k, ":"); if (c) { rest = trim(substr(k, c + 1)); k = substr(k, 1, c - 1) }
        prk = (trim(k) == "pull_request"); pind = -1; pk = ""
        if (prk) pr = 1
        if (prk && rest != "") filt = 1
      } else if (prk) {
        # A key of pull_request sits at its first deeper column; a list item
        # can sit there too, or deeper.
        if (pind < 0) pind = ind
        t2 = trim(nocomment(line))
        if (ind == pind && t2 !~ /^-/) {
          k = t2; rest = ""; c = index(k, ":"); if (c) { rest = trim(substr(k, c + 1)); k = trim(substr(k, 1, c - 1)) }
          # GitHub refuses both lists on one event, so a second one is filt.
          if ((k == "paths" || k == "paths-ignore") && pkind == "") {
            pk = k; pkind = k
            if (rest ~ /^\[.*\]$/) {
              m = split(substr(rest, 2, length(rest) - 2), items, ",")
              for (i = 1; i <= m; i++) pat(items[i])
            } else if (rest != "") filt = 1
          } else { pk = ""; filt = 1 }
        } else if (pk != "" && t2 ~ /^-/) pat(substr(t2, 2))
        else filt = 1
      }
      next
    }
    in_on = 0
  }
  if (line ~ /^on:/) {
    injobs = 0; jind = -1; cur = 0
    v = line; sub(/^on:/, "", v); v = trim(nocomment(v))
    if (v == "") { in_on = 1; child = -1 }
    else if (v ~ /^\[.*\]$/) {
      m = split(substr(v, 2, length(v) - 2), items, ",")
      for (i = 1; i <= m; i++) if (trim(items[i]) == "pull_request") pr = 1
    } else if (v == "pull_request") pr = 1
    next
  }
  if (line ~ /^[ \t]*$/) next
  if (line ~ /^[ \t]*#/) {
    if (injobs && job > 0 && indent(line) > jind && line ~ /^[ \t]*#[ \t]*gate:([ \t]|$)/) {
      g = line; sub(/^[ \t]*#[ \t]*gate:/, "", g); g = trim(g)
      if (g != "") marked[++nm] = g
    }
    next
  }
  match(line, /^ *(- +)?/); col = RLENGTH
  t = substr(line, col + 1)
  ind = indent(line); dash = (col > ind); bare = (line ~ /^ *-[ \t]*$/)
  if (ind == 0) { injobs = (unq(line) ~ /^jobs:/); jind = -1; cur = 0; next }
  if (injobs) {
    if (jind < 0) jind = ind
    if (ind <= jind) {
      job++; jk = -1; insteps = 0; inneeds = 0; cur = 0
      jn = trim(t); sub(/:.*$/, "", jn); idx[jn] = job
    }
    else {
      if (jk < 0) jk = ind
      if (ind == jk && !dash && !bare) {
        cur = 0; insteps = (unq(t) ~ /^steps:/); sind = -1; inneeds = 0
        kt = unq(t)
        if (kt ~ /^if:([ \t]|$)/) jif[job] = 1
        if (kt ~ /^needs:([ \t]|$)/) {
          v = trim(nocomment(substr(kt, 7)))
          if (v == "") inneeds = 1
          else needs(job, v)
        }
      } else if (inneeds) {
        # A name or a list can sit after a dash, on its own line under the key,
        # or on the line under a bare dash.
        if (!bare) needs(job, nocomment(t))
      } else if (insteps) {
        # The keys of a step sit at the column right after its dash; a
        # deeper `if:`, as under `with:`, belongs to something else. A bare
        # dash puts the first key on the next line, so that line sets it.
        if ((dash || bare) && sind < 0) sind = ind
        if ((dash || bare) && ind == sind) { cur = ++step; scol = (bare ? -1 : col) }
        else if (cur && scol < 0) scol = col
        if (cur && col == scol && unq(t) ~ /^if:([ \t]|$)/) sif[cur] = 1
      }
    }
  }
  if (t ~ /^run:([ \t]|$)/) {
    v = trim(substr(t, 5))
    vn = trim(nocomment(v))
    if (vn ~ /^[|>]([-+]?[1-9]?|[1-9]?[-+]?)$/) { blk = col; blk_run = (vn ~ /^\|/); next }
    if (v != "" && v !~ /^>/) { runs[++n] = v; rj[n] = job; rs[n] = cur }
    next
  }
  c = index(t, ":")
  if (c && trim(nocomment(substr(t, c + 1))) ~ /^[|>]([-+]?[1-9]?|[1-9]?[-+]?)$/) { blk = col; blk_run = 0 }
  else if (dash && trim(nocomment(t)) ~ /^[|>]([-+]?[1-9]?|[1-9]?[-+]?)$/) { blk = ind; blk_run = 0 }
}
END {
  if (pr && !filt) print (pkind != "" ? "PR " pkind : "PR")
  else print "NOPR"
  # A job can name a job further down the file, so the chain is closed here,
  # pass after pass, until no job changes.
  for (j = 1; j <= job; j++) skip[j] = jif[j]
  do {
    changed = 0
    for (j = 1; j <= job; j++) {
      if (skip[j]) continue
      for (i = 1; i <= nn[j]; i++) {
        m = nd[j, i]
        if (!(m in idx) || skip[idx[m]]) { skip[j] = 1; changed = 1; break }
      }
    }
  } while (changed)
  for (i = 1; i <= n; i++) if (!skip[rj[i]] && !sif[rs[i]]) print runs[i]
  for (i = 1; i <= nm; i++) print marked[i]
}'

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# changed: the files the branch changes since base, read once into
# $tmp/changed, each name ended by a NUL so git does not quote it.
changed() {
  [ ! -f "$tmp/changed" ] || return 0
  git -C "$wt" diff -z --name-only "$base...HEAD" > "$tmp/changed.new" 2> "$tmp/git.err" \
    || die "cannot diff $base...HEAD in $wt: $(tail -n 1 "$tmp/git.err")"
  mv "$tmp/changed.new" "$tmp/changed"
}

# runs_on <kind> <pattern file>: exit 0 when a filter of that kind lets the
# workflow run for the branch's files. A pattern it cannot read, or none,
# counts as one that skips it, and so does a diff of more than 3,000 files,
# since GitHub reads only that many, in an order we cannot see.
runs_on() {
  local kind="$1" p re="" f
  while IFS= read -r p; do
    case "$p" in ""|*[!A-Za-z0-9._/*-]*) return 1 ;; esac
    # @ is no pattern sign, so it holds each ** while * turns into [^/]*.
    p="${p//./\\.}"; p="${p//\*\*\//@D}"; p="${p//\*\*/@A}"; p="${p//\*/[^/]*}"
    p="${p//@D/(.*/)?}"; p="${p//@A/.*}"
    re="$re|$p"
  done < "$2"
  [ -n "$re" ] || return 1
  re="^(${re#|})$"
  changed
  [ "$(tr -cd '\0' < "$tmp/changed" | wc -c)" -le 3000 ] || return 1
  while IFS= read -r -d '' f; do
    if [[ $f =~ $re ]]; then [ "$kind" != paths ] || return 0
    elif [ "$kind" = paths-ignore ]; then return 0; fi
  done < "$tmp/changed"
  return 1
}

# names[i] is a workflow that runs on pull requests; $tmp/<i> holds its run
# commands.
names=(); i=0
dir="$wt/.github/workflows"
if [ -d "$dir" ]; then
  while IFS= read -r f; do
    rm -f "$tmp/pat"
    awk -v pf="$tmp/pat" "$prog" "$f" > "$tmp/all" 2>/dev/null || continue
    case "$(head -n 1 "$tmp/all")" in
      PR) ;;
      "PR paths") runs_on paths "$tmp/pat" || continue ;;
      "PR paths-ignore") runs_on paths-ignore "$tmp/pat" || continue ;;
      *) continue ;;
    esac
    i=$((i + 1)); tail -n +2 "$tmp/all" > "$tmp/$i"
    names+=("$(basename "$f")")
  done < <(find "$dir" -maxdepth 1 -type f \( -name '*.yml' -o -name '*.yaml' \) | LC_ALL=C sort)
fi

for cmd in "$@"; do
  file=""; j=0
  for name in ${names[@]+"${names[@]}"}; do
    j=$((j + 1))
    if grep -Fxq -- "$cmd" "$tmp/$j"; then file="$name"; break; fi
  done
  if [ -n "$file" ]; then printf 'ci %s · %s\n' "$file" "$cmd"
  else printf 'here · %s\n' "$cmd"; fi
done
