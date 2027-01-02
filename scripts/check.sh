#!/usr/bin/env bash
# check.sh: find leaks before they reach the public repo.
#
#   check.sh               scan every tracked file (the Repo check on GitHub)
#   check.sh <path>...     scan every file under these paths, tracked or not
#   check.sh --staged      scan only the lines and paths the index adds (the pre-commit hook)
#   check.sh --commit-msg <file>
#                          the subject and README checks only, on the index and that message (the commit-msg hook)
#
# Checks: an absolute home path, an email address unless it is in the reserved
# .invalid domain, and each pattern in the owner's private word list,
# ${PRIVATE_WORDS:-<git common dir>/info/private-words}: one word or regex per
# line, case-insensitive, blank and `#` lines skipped. The list is local and
# never tracked; without it that check is skipped. Private words are matched
# against file paths too. Last, a relative path in a `.md`, `.sh`, or `.py` file
# under skills/, core/, agents/, or hooks/ must point to a file: a path in
# a skill starts at the skill's folder, a path in core/, agents/, or hooks/
# at the file's own folder, and `$here/` in a script at the script's folder.
# A skill for this repo alone sits in .agents/skills/<name>/, and each rule
# below that names skills/ or skills/<name>/ holds there too.
# A path is read when
# it starts with `../`, when its first folder exists there, or when it is a
# bare `.md`, `.sh`, or `.py` file name, with no `/`, of a file there; a path
# that starts with `./`, holds `<`, `{`, `*`, or `$`, or is on the allow list
# below is skipped.
# A .md file under skills/<name>/, other than the skill's README.md, or under
# core/, agents/, or hooks/ must not say "in Claude Code" or "in Codex", or
# name the Skill tool as "with the Skill tool": a skill says each step
# once, and core/subagents/harness.md holds each harness's tool. A line that starts
# with description: is skipped.
#
# In tree and --staged mode, the whole-repo checks below read the index, so the
# hook sees what the commit holds. Each `copy` or `heavy adaptation` row in
# THIRD_PARTY_NOTICES.md needs its upstream's license next to it:
# `skills/<name>/LICENSE` for a skill, `core/LICENSE-<owner>` for a
# core file, <owner> from the section's `## <owner>/<repo>` heading.
# Each skill with a SKILL.md needs a README.md with the headings `## Use it
# when`, `## What you get`, `## Needs`, and `## Fits with`, plus `## Credits`
# when THIRD_PARTY_NOTICES.md lists it or a file inside it. Each SKILL.md needs
# a frontmatter (a `---` first line and a closing `---` line), a `name` equal to
# its folder, and a `description` that is not empty. Each SKILL.md also stays in
# Anthropic's limits: a body under 500 lines, a `description` of at most 1024
# characters, and a `name` of at most 64. The top AGENTS.md stays under 200
# lines, Anthropic's limit for a CLAUDE.md. An agent file, a `.md` under
# skills/, core/, agents/, hooks/, or rules/ other than a README.md, or the top
# AGENTS.md, CLAUDE.md, or CONTEXT.md, has at most 30,000 characters, what one
# command shows an agent before it cuts the text. rules/shared.md must be in the
# index and hold text. A tracked file that starts with `#!` has the run bit,
# mode 100755 in the index. No file sits in a `tests/` folder inside a skill
# folder, core/, agents/, or hooks/: tests live in the top-level tests/
# folder. Each skill agent,
# `skills/<name>/agents/<agent>.md`, and each shared agent, the explorer and
# the runner in `agents/<agent>.md`, needs a frontmatter, a `name` equal to its
# file name without `.md`, a `description` that is not empty, and a `tier:`
# and a `checker:` line, and core/subagents/model-tiers.md well-formed tables, as
# `core/subagents/agents.sh` says. Each skill's SKILL.md and its agents/openai.yaml
# agree on who may start it: disable-model-invocation: true in SKILL.md needs
# policy.allow_implicit_invocation: false in agents/openai.yaml, and the other
# way round.
#
# With --commit-msg, the subject check comes first: the first message line that
# is not blank or `#` is the subject, and over 50 characters is a problem,
# unless it starts `Merge ` or `Revert `. `Readme: unchanged` and a merge skip
# only the README check.
#
# The README check runs only with --commit-msg: a commit that changes a file
# under `skills/<name>/` needs `skills/<name>/README.md` in it too, unless a line
# of the message is `Readme: unchanged`. A change to a core file, or to a
# file in agents/ or hooks/, asks for the README of each skill that reads it.
# A skill reads a core file when one of
# its files names it or a folder that holds it, when it reads another file in
# the same core subfolder, or when a core file it reads names or includes it. A
# bare name there is a file of the commit, or of HEAD when the commit deletes
# it. A merge commit is skipped. The change is the index against HEAD, and git tells
# a hook nothing about an amend, so an amend is judged by what it adds to the
# commit it replaces.
#
# Exit 0: `check: clean` on stdout.
# Exit 1: one `<file>:<line>: <kind>: <match>` line per problem on stderr (or
# `<path>: <problem>` for a check of a whole file or folder),
# then `check: <n> problem(s) found`.
# Exit 64: a wrong command line, its usage on stderr.
set -euo pipefail

scripts="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$scripts/../core/die.sh"
usage='usage: check.sh [<path>... | --staged | --commit-msg <file>]'

# report: print the problems and exit 1, or print `check: clean` and exit 0.
report() {
  if [ ${#problems[@]} -eq 0 ]; then
    echo "check: clean"
    exit 0
  fi
  printf '%s\n' "${problems[@]}" >&2
  printf 'check: %d problem(s) found\n' "${#problems[@]}" >&2
  exit 1
}

# A home path is not part of a longer name: it does not follow a letter or a
# digit, so example.com/home/x is not one. The char before it is cut from the match.
home_re='(^|[^A-Za-z0-9._-])/(Users|home)/[A-Za-z0-9._-]+'
email_re='[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'
# Paths a skill or a core file names in the user's repo, not in its own
# folder, as `<skill folder or core folder> <path>`, one per line.
allowed_paths='skills/audit-agent-files scripts/check.sh
skills/audit-agent-files scripts/hook-lines.sh
skills/embed-source scripts/sync-repos.sh'

staged=0; msg=""; paths=()
while [ $# -gt 0 ]; do
  case "$1" in
    --staged) staged=1; shift ;;
    --commit-msg) [ $# -ge 2 ] || die_usage "$usage" "--commit-msg takes a file"; msg="$2"; shift 2 ;;
    -*) die_usage "$usage" "unknown flag $1" ;;
    *) paths+=("$1"); shift ;;
  esac
done
[ "$staged" = 0 ] || [ ${#paths[@]} -eq 0 ] || die_usage "$usage" "--staged takes no paths"
[ -z "$msg" ] || { [ "$staged" = 0 ] && [ ${#paths[@]} -eq 0 ]; } || die_usage "$usage" "--commit-msg takes no other flag or path"
if [ -n "$msg" ]; then
  [ -f "$msg" ] || die "no such file: $msg"
  case "$msg" in /*) ;; *) msg="$PWD/$msg" ;; esac
fi
# Paths are given from the caller's folder; the scan runs from the repo root.
prefix="$(git rev-parse --show-prefix)" || die "not inside a git repo"
for i in ${paths[@]+"${!paths[@]}"}; do
  [ -e "${paths[$i]}" ] || die "no such path: ${paths[$i]}"
  case "${paths[$i]}" in /*) ;; *) paths[$i]="$prefix${paths[$i]}" ;; esac
done
cd "$(git rev-parse --show-toplevel)"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
problems=()

# in_index <path>: the path is in the index, so the commit holds it.
in_index() { git cat-file -e ":$1" 2>/dev/null; }

# skill_dirs: each `skills/<name>` and `.agents/skills/<name>` folder whose
# SKILL.md is in the index.
skill_dirs() { git ls-files -- 'skills/*/SKILL.md' '.agents/skills/*/SKILL.md' | sed -nE 's#^((\.agents/)?skills/[^/]+)/SKILL\.md$#\1#p'; }

# agent_files: each skill agent file, `agents/<agent>.md` in a skill folder,
# and each shared agent file, `agents/<agent>.md`, in the index.
agent_files() {
  git ls-files -- 'skills/*/agents/*.md' '.agents/skills/*/agents/*.md' 'agents/*.md' |
    grep -E '^(((\.agents/)?skills/[^/]+/)?agents/[^/]+)$' || true
}

# instruction_files: each file an agent reads as instructions, in the index.
instruction_files() {
  git -c core.quotePath=false ls-files -- '.agents/skills/*.md' 'skills/*.md' 'core/*.md' 'agents/*.md' 'hooks/*.md' 'rules/*.md' AGENTS.md CLAUDE.md CONTEXT.md |
    grep -vE '(^|/)README\.md$' || true
}

# hook_files: each hook, a top-level `hooks/*.sh`, in the index.
hook_files() { git ls-files -- 'hooks/*.sh' | awk -F/ 'NF == 2'; }

# place <path>: sort a path as the checks read it, into area, top, and base. A
# file in a skill folder is area=skill, with top and base its skill's folder,
# since its paths start there. A file in a loaded folder, core/, agents/, or
# hooks/, or that folder alone, is area=loaded, with top that folder and base
# the file's own folder, since its paths start there. Any other path: exit 1.
place() {
  case "$1" in
    skills/*/*|.agents/skills/*/*) top="${1#*skills/}"; top="${1%%skills/*}skills/${top%%/*}"; area=skill; base="$top" ;;
    core|core/*|agents|agents/*|hooks|hooks/*) top="${1%%/*}"; area=loaded; base="${1%/*}" ;;
    *) return 1 ;;
  esac
}

# chars_awk: awk's chars(s), the characters of s. Under LC_ALL=C awk counts
# bytes, so the UTF-8 continuation bytes come off.
chars_awk='function chars(s,  t) { t = s; return length(s) - gsub(/[\200-\277]/, "", t) }'

# frontmatter_problems <want>: the problems of a SKILL.md frontmatter on
# stdin, one per line: no frontmatter, a `name` that is not <want>, the
# skill's folder name, an empty `description`, and Anthropic's SKILL.md
# limits: `body too long` at 500 lines or more under the frontmatter,
# `description too long` over 1024 characters, and `name too long` over 64.
# frontmatter.awk reads the header.
frontmatter_problems() {
  local want="$1"
  LC_ALL=C awk -v want="$want" -f "$scripts/../core/frontmatter.awk" -f <(printf '%s\n' "$chars_awk") -f <(cat <<'AWK'
    END { if (!fm_closed) { print "missing frontmatter"; exit }
          name = fm["name"]; desc = fm["description"]; body = fm_nbody
          if (name != want) print "name does not match folder: " (name == "" ? "(none)" : name)
          if (desc == "") print "empty description"
          if (body >= 500) print "body too long: " body " lines (limit: under 500)"
          if (chars(desc) > 1024) print "description too long: " chars(desc) " characters (limit: 1024)"
          if (chars(name) > 64) print "name too long: " chars(name) " characters (limit: 64)" }
AWK
)
}

# frontmatter_value <awk expression>: the value the expression reads from the
# frontmatter on stdin.
frontmatter_value() { LC_ALL=C awk -f "$scripts/../core/frontmatter.awk" -f <(printf 'END { print %s }\n' "$1"); }

# subject_problems <file>: `commit subject too long` when the subject of the
# message <file> is over 50 characters, git's limit. The subject is the first
# line that is not blank or a `#` comment; git strips trailing blanks on save.
# A `Merge ` or `Revert ` subject is git's own and passes.
subject_problems() {
  LC_ALL=C awk -f <(printf '%s\n' "$chars_awk") -f <(cat <<'AWK'
    /^[[:space:]]*$/ || /^#/ { next }
    { s = $0; sub(/[ \t\r]+$/, "", s)
      if (s !~ /^(Merge|Revert) / && chars(s) > 50) print "commit subject too long: " chars(s) " characters (limit: 50)"
      exit }
AWK
) "$1"
}

# refs <file> <text> [<files>]: each relative path that <file> names, read from
# the file <text>, as `<line>\t<path>\t<from>/<path>`, by the rules in the
# header. A bare file name is looked up in <files>, one path per line
# with a newline at each end, when given, else in the work tree.
refs() {
  local f="$1" text="$2" files="${3:-}" area top base line tok p from nl=$'\n'
  place "$f" || return 0
  case "$f" in *.md|*.sh|*.py) ;; *) return 0 ;; esac
  while IFS=$'\t' read -r line tok; do
    while [ "${tok%.}" != "$tok" ]; do tok="${tok%.}"; done
    case "$tok" in
      '$here/'*) case "$f" in *.sh) ;; *) continue ;; esac
                 p="${tok#\$here/}"; from="$(dirname "$f")" ;;
      /*|./*) continue ;;
      ../*) p="$tok"; from="$base" ;;
      */*) [ -d "$base/${tok%%/*}" ] || continue; p="$tok"; from="$base" ;;
      *) if [ -n "$files" ]; then
           case "$files" in *"$nl$base/$tok$nl"*) ;; *) continue ;; esac
         else
           [ -f "$base/$tok" ] || continue
         fi
         p="$tok"; from="$base" ;;
    esac
    case "$p" in *[\<\>{}*\$~]*) continue ;; esac
    case "$nl$allowed_paths$nl" in *"$nl$base $p$nl"*) continue ;; esac
    printf '%s\t%s\t%s\n' "$line" "$p" "$from/$p"
  done < <(awk '{ s = $0; gsub(/[^A-Za-z0-9_.\/<>{}*$~-]/, " ", s); n = split(s, w, " ")
                  for (i = 1; i <= n; i++) if (w[i] ~ /\// || w[i] ~ /\.(md|sh|py)\.*$/) print FNR "\t" w[i] }' "$text")
}

# core_refs <files>: the core paths that the index files named on stdin
# name, one per line, `.` and `..` folded, with bare names looked up in <files>,
# as refs takes it. A path inside a core subfolder becomes that subfolder, since
# the files of one subfolder work as one unit.
core_refs() {
  local f area top base
  while IFS= read -r f; do refs "$f" <(git show ":$f") "$1"; done | cut -f3 | awk -F/ '
    { n = 0; for (i = 1; i <= NF; i++) { if ($i == "" || $i == ".") continue
                                         if ($i == "..") { if (n) n--; continue }
                                         p[++n] = $i }
      if (n == 0) next
      s = p[1]; for (i = 2; i <= n; i++) s = s "/" p[i]
      print s }' | while IFS= read -r f; do
    if place "$f" && [ "$area" = loaded ]; then
      if [ "$f" = "$top" ]; then printf '%s\n' "$top"; else f="${f#"$top"/}"; printf '%s\n' "$top/${f%%/*}"; fi
    fi
  done | sort -u
}

# under <reads> <paths>: print each line of the file <paths> that is a line of
# the file <reads>, or inside one.
under() {
  awk -F '\t' 'NR == FNR { r[$0] = 1; next }
                { for (k in r) if ($1 == k || index($1, k "/") == 1) { print; next } }' "$1" "$2"
}

# --commit-msg: the subject check, then the README check; the pre-commit hook
# ran the rest. Each skill the commit changes needs its README in the commit
# too, unless a message line is `Readme: unchanged`. A merge skips the README
# check: each side's commits passed.
if [ -n "$msg" ]; then
  while IFS= read -r p; do problems+=("$p"); done < <(subject_problems "$msg")
  if grep -qE '^Readme: unchanged[[:space:]]*$' "$msg" || git rev-parse -q --verify MERGE_HEAD >/dev/null; then
    report
  fi
  git -c core.quotePath=false diff --cached --name-only --no-renames > "$tmp/changed"
  : > "$tmp/asked"; : > "$tmp/core"
  while IFS= read -r f; do
    place "$f" || continue
    if [ "$area" = skill ]; then printf '%s\n' "$top" >> "$tmp/asked"; else printf '%s\n' "$f" >> "$tmp/core"; fi
  done < "$tmp/changed"
  if [ -s "$tmp/core" ]; then
    # A bare name links to a file the commit holds, or one HEAD holds that the
    # commit deletes, whatever the work tree has. A first commit has no HEAD yet.
    head_files=""
    if git rev-parse -q --verify HEAD >/dev/null; then
      head_files="$(git -c core.quotePath=false ls-tree -r --name-only HEAD)"
    fi
    files=$'\n'"$({ git -c core.quotePath=false ls-files; printf '%s\n' "$head_files"; } | sort -u)"$'\n'
    while IFS= read -r f; do
      printf '%s\n' "$f" | core_refs "$files" | awk -v f="$f" '{ print f "\t" $0 }'
    done < <(git -c core.quotePath=false ls-files | while IFS= read -r f; do
      if place "$f" && [ "$area" = loaded ]; then printf '%s\n' "$f"; fi
    done) > "$tmp/edges"
    while IFS= read -r skill; do
      git ls-files -- "$skill/" | core_refs "$files" > "$tmp/reads"
      while :; do
        { cat "$tmp/reads"; under "$tmp/reads" "$tmp/edges" | cut -f2; } | sort -u > "$tmp/next"
        cmp -s "$tmp/next" "$tmp/reads" && break
        mv "$tmp/next" "$tmp/reads"
      done
      [ -z "$(under "$tmp/reads" "$tmp/core")" ] || echo "$skill" >> "$tmp/asked"
    done < <(skill_dirs)
  fi
  sort -u -o "$tmp/asked" "$tmp/asked"
  while IFS= read -r skill; do
    grep -qxF "$skill/README.md" "$tmp/changed" \
      || problems+=("$skill: changed without its README; add \"Readme: unchanged\" to the message to skip")
  done < "$tmp/asked"
  report
fi

# root: the folder the scanned files are read from. files: the files to scan,
# relative to root. names: the file paths to match private words against.
root="."; files=(); names=()
if [ "$staged" = 1 ]; then
  # Each staged file is copied to $tmp/staged with every line it does not add
  # blanked, so a hit keeps its real line number.
  root="$tmp/staged"
  git -c core.quotePath=false diff --cached -U0 --no-color --diff-filter=ACMR | awk '
    /^diff --git /     { hdr = 1; next }
    hdr && /^\+\+\+ /  { f = substr($0, 7); next }
    /^@@ /             { hdr = 0; sub(/^\+/, "", $3); n = split($3, p, ",")
                         c = p[1] + 0; d = (n > 1 ? p[2] + 0 : 1)
                         for (i = c; i < c + d; i++) print f "\t" i }
  ' > "$tmp/added"
  while IFS= read -r f; do
    mkdir -p "$root/$(dirname "$f")"
    git show ":$f" | awk -F '\t' -v f="$f" '
      NR == FNR { if ($1 == f) keep[$2] = 1; next }
      { print ((FNR in keep) ? $0 : "") }
    ' "$tmp/added" - > "$root/$f"
    files+=("$f")
  done < <(cut -f1 "$tmp/added" | sort -u)
  while IFS= read -r f; do names+=("$f"); done < <(git -c core.quotePath=false diff --cached --name-only --diff-filter=ACR)
elif [ ${#paths[@]} -eq 0 ]; then
  while IFS= read -r f; do [ -f "$f" ] && files+=("$f"); done < <(git -c core.quotePath=false ls-files)
  names=(${files[@]+"${files[@]}"})
else
  while IFS= read -r f; do files+=("$f"); done < <(find "${paths[@]}" -type f -not -path '*/.git/*')
  names=(${files[@]+"${files[@]}"})
fi

words_file="${PRIVATE_WORDS:-$(git rev-parse --path-format=absolute --git-common-dir)/info/private-words}"
words=""
if [ -f "$words_file" ]; then
  grep -vE '^[[:space:]]*(#|$)' "$words_file" > "$tmp/words" || true
  [ -s "$tmp/words" ] && words="$tmp/words"
fi

# scan <kind> <grep args>...: add every hit in the files as
# `<file>:<line>: <kind>: <match>`.
scan() {
  local kind="$1" hit; shift
  [ ${#files[@]} -gt 0 ] || return 0
  local file line match
  while IFS= read -r hit; do
    file="${hit%%:*}"; line="${hit#*:}"; line="${line%%:*}"; match="${hit#*:*:}"
    case "$kind:$match" in "home path:/"[Uh]*) ;; "home path:"*) match="${match:1}" ;; esac
    # RFC 2606 reserves .invalid, so no one can receive mail there; tests write one whole.
    case "$kind:$match" in "email:"*.invalid) continue ;; esac
    problems+=("$file:$line: $kind: $match")
  done < <(cd "$root" && grep -nHIo "$@" -- "${files[@]}" || true)
}

scan "home path" -E -e "$home_re"
scan "email" -E -e "$email_re"

# Each relative path must exist in the work tree. The text is read from root,
# so --staged reads only the added lines; the files they name are looked up
# from the repo top, where this script now runs.
for f in ${files[@]+"${files[@]}"}; do
  while IFS=$'\t' read -r line p path; do
    [ -e "$path" ] || problems+=("$f:$line: missing path: $p")
  done < <(refs "$f" "$root/$f")
done

# A skill says each step once, for every harness; core/subagents/harness.md holds each
# harness's tool. A README, for people, and a description: line, which names
# each harness's command form, may name a harness.
for f in ${files[@]+"${files[@]}"}; do
  case "$f" in *.md) place "$f" || continue ;; *) continue ;; esac
  [[ $f =~ ^(\.agents/)?skills/[^/]+/README\.md$ ]] && continue
  while IFS=$'\t' read -r line kind phrase; do
    problems+=("$f:$line: $kind: $phrase")
  done < <(awk '
    /^description:/ { next }
    match($0, /(^|[^[:alpha:]])[Ii]n (Claude Code|Codex)([^[:alpha:]]|$)/) {
      s = substr($0, RSTART, RLENGTH); sub(/^[^[:alpha:]]/, "", s); sub(/[^[:alpha:]]$/, "", s)
      print FNR "\tharness branch\t" s
    }
    match($0, /(^|[^[:alpha:]])[Ww]ith the Skill tool([^[:alpha:]]|$)/) {
      s = substr($0, RSTART, RLENGTH); sub(/^[^[:alpha:]]/, "", s); sub(/[^[:alpha:]]$/, "", s)
      print FNR "\tharness tool\t" s
    }' "$root/$f")
done

if [ ${#paths[@]} -eq 0 ]; then
  # rows: `<line>\t<owner>\t<path>\t<level>` for each table row of
  # THIRD_PARTY_NOTICES.md whose first cell is one backticked path.
  rows=""
  if in_index THIRD_PARTY_NOTICES.md; then
    rows="$(git show :THIRD_PARTY_NOTICES.md | awk '
      /^## / { split($2, o, "/"); owner = o[1]; next }
      /^\|/  { n = split($0, c, "|"); p = c[2]; lv = c[n - 1]
               gsub(/^[ \t]+|[ \t]+$/, "", p); gsub(/^[ \t]+|[ \t]+$/, "", lv)
               if (p !~ /^`[^`]+`$/) next
               gsub(/`/, "", p); print FNR "\t" owner "\t" p "\t" lv }')"
  fi
  while IFS=$'\t' read -r line owner p level; do
    case "$level" in copy*|"heavy adaptation"*) ;; *) continue ;; esac
    case "$p" in
      # place takes a file, and a row can name the skill folder alone.
      skills/*|.agents/skills/*) place "$p/LICENSE"; lic="$top/LICENSE" ;;
      core/*) lic="core/LICENSE-$owner" ;;
      *) continue ;;
    esac
    in_index "$lic" || problems+=("THIRD_PARTY_NOTICES.md:$line: missing license: $lic")
  done <<< "$rows"

  # One pass over the skills: each one's README, its frontmatter, and who may
  # start it.
  while IFS= read -r skill; do
    if in_index "$skill/README.md"; then
      headings=("Use it when" "What you get" "Needs" "Fits with")
      awk -F '\t' -v s="$skill" '$3 == s || index($3, s "/") == 1 { f = 1 } END { exit !f }' <<<"$rows" \
        && headings+=("Credits")
      readme="$(git show ":$skill/README.md")"
      # Not a pipe: grep -q stops at its hit, and pipefail then fails the pipe
      # when printf still writes.
      for h in "${headings[@]}"; do
        grep -qxF -e "## $h" <<<"$readme" || problems+=("$skill/README.md: missing heading: ## $h")
      done
    else
      problems+=("$skill: missing file: README.md")
    fi

    git show ":$skill/SKILL.md" > "$tmp/SKILL.md"
    while IFS= read -r p; do problems+=("$skill/SKILL.md: $p"); done < <(frontmatter_problems "${skill##*/}" < "$tmp/SKILL.md")

    # Claude Code and Antigravity read disable-model-invocation in SKILL.md, and
    # Codex reads policy.allow_implicit_invocation in agents/openai.yaml, so the two must agree.
    yaml="$skill/agents/openai.yaml"
    lock="$(frontmatter_value 'fm["disable-model-invocation"]' < "$tmp/SKILL.md")"
    codex=""
    if in_index "$yaml"; then
      # One frontmatter reader for both files, since a second YAML parser for one key would have to be kept in step.
      codex="$({ printf -- '---\n'; git show ":$yaml"; } | frontmatter_value 'fm_map["policy", "allow_implicit_invocation"]')"
    elif [ "$lock" = true ]; then
      problems+=("$yaml: missing file: SKILL.md sets disable-model-invocation: true"); continue
    fi
    if [ "$lock" = true ] && [ "$codex" != false ]; then
      problems+=("$yaml: allow_implicit_invocation is not false, but SKILL.md sets disable-model-invocation: true")
    elif [ "$lock" != true ] && [ "$codex" = false ]; then
      problems+=("$yaml: allow_implicit_invocation is false, but SKILL.md does not set disable-model-invocation: true")
    fi
  done < <(skill_dirs)

  # rules/shared.md holds the rules every harness loads, so it must have text.
  if ! in_index rules/shared.md || [ -z "$(git show :rules/shared.md | tr -d '[:space:]')" ]; then
    problems+=("rules/shared.md: missing or empty")
  fi

  # The top AGENTS.md stays under 200 lines, Anthropic's limit for a CLAUDE.md.
  if in_index AGENTS.md; then
    n="$(git show :AGENTS.md | wc -l | tr -d ' ')"
    if [ "$n" -ge 200 ]; then problems+=("AGENTS.md: too long: $n lines (limit: under 200)"); fi
  fi

  # One command shows an agent about 30,000 characters and cuts the rest.
  # \001 is in no .md file, so awk reads the file as one record.
  while IFS= read -r f; do
    n="$(git show ":$f" | LC_ALL=C awk -v RS='\001' "$chars_awk"' { n += chars($0) } END { print n + 0 }')"
    if [ "$n" -gt 30000 ]; then problems+=("$f: too long: $n characters (limit: 30000)"); fi
  done < <(instruction_files)

  # A file that starts with #! is meant to run by path, which needs the run bit.
  # git grep picks the few files with a #! line, so the hook reads few blobs.
  while IFS= read -r -d '' f; do
    read -r mode sha _ < <(git ls-files -s -- "$f")
    [ "$mode" = 100644 ] || continue
    if [ "$(git cat-file -p "$sha" | head -c 2)" = '#!' ]; then
      problems+=("$f: starts with #! but is not executable")
    fi
  done < <(git grep --cached -lz -I -e '^#!')

  # Tests live in the top-level tests/ folder: link.sh links each skill
  # folder into every harness, so a test there ships with the skill.
  while IFS= read -r f; do
    place "$f" || continue
    case "/${f#"$top"/}" in */tests/*) problems+=("$f: test file in a skill folder, core/, agents/, or hooks/; tests go in the top-level tests/ folder") ;; esac
  done < <(git -c core.quotePath=false ls-files)

  export MODEL_TIERS="$tmp/model-tiers.md"
  if in_index core/subagents/model-tiers.md; then
    git show ":core/subagents/model-tiers.md" > "$MODEL_TIERS"
    while IFS= read -r p; do problems+=("core/subagents/model-tiers.md:$p"); done < <(bash "$scripts/../core/subagents/agents.sh" tiers)
  elif [ -n "$(agent_files)" ]; then
    problems+=("core/subagents/model-tiers.md: missing")
  fi
  while IFS= read -r f; do
    while IFS= read -r p; do problems+=("$p"); done < <(git show ":$f" | bash "$scripts/../core/subagents/agents.sh" check "$f")
  done < <(agent_files)

  # Each hook names in its hook lines when each harness runs it, since
  # link.sh wires a hook only from those lines.
  while IFS= read -r f; do
    while IFS= read -r p; do problems+=("$f:$p"); done < <(git show ":$f" | bash "$scripts/hook-lines.sh" check)
  done < <(hook_files)
fi
if [ -n "$words" ]; then
  scan "private word" -iE -f "$words"
  if [ ${#names[@]} -gt 0 ]; then
    while IFS= read -r hit; do
      problems+=("${names[${hit%%:*} - 1]}: private word in path: ${hit#*:}")
    done < <(printf '%s\n' "${names[@]}" | grep -noiE -f "$words" || true)
  fi
fi

report
