#!/usr/bin/env bash
# sync-harnesses.sh: check that Claude Code, Codex, and Antigravity on this
# machine have the repo's skills, subagents, and hooks and the owner's rules,
# that each model the try orders of core/subagents/model-tiers.md reach is offered,
# for every company, and that no try order reaches a company it marks not in use.
#
#   sync-harnesses.sh
#
# First it runs the repo's link.sh, which remakes every missing link, then
# `link.sh --status`, which names each link and file and where it is. Then
# it prints one line per harness with its counts, one `fixed:` line per link
# link.sh made, one `problem:` line per thing still missing or a model no list
# offers, and one `skip:` line per check it could not run. Exit 1 when a problem line printed, else 0. Every install
# path comes from link.sh's status lines, so its env settings hold, the
# rules files' too; the model lists come from HOME.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
root="$(cd "$here/../../.." && pwd -P)"

problems=(); fixed=(); link_problems=()

# tilde <text>: the text with $HOME/ written as ~/. The ~/ sits in a
# variable, since Bash 3.2 keeps the backslash of a literal \~/.
tilde() { local t='~/'; printf '%s' "${1//"$HOME"\//$t}"; }

problem() { problems+=("problem: $(tilde "$1")"); }

# link.sh is the one writer of links, and the one that knows where each
# goes. Its stdout names each change; --status names each target's state.
lout="$(mktemp)"; lerr="$(mktemp)"; trap 'rm -f "$lout" "$lerr"' EXIT
targets=()
if bash "$root/scripts/link.sh" >"$lout" 2>"$lerr"; then
  while IFS= read -r l; do fixed+=("fixed: $(tilde "$l")"); done < "$lout"
  if bash "$root/scripts/link.sh" --status >"$lout" 2>"$lerr"; then
    while IFS= read -r l; do targets+=("$l"); done < "$lout"
  else
    link_problems+=("problem: link.sh failed: $(tilde "$(tail -n 1 "$lerr")")")
  fi
else
  link_problems+=("problem: link.sh failed: $(tilde "$(tail -n 1 "$lerr")")")
fi

# Each count_* sets `got` rather than print it, so its problem lines land in
# this shell, not in a subshell's copy of the list.

# count_targets <harness> <kind> <noun> [<status harness>]: how many of
# link.sh's targets of that kind and status harness, the harness when not
# given, are ok. A target with no why gets a problem line here; one with a
# why gets its own below.
count_targets() {
  local n=0 total=0 t st kind h name path folder why
  for t in ${targets[@]+"${targets[@]}"}; do
    IFS=$'\t' read -r st kind h name path folder why <<< "$t"
    [ "$kind" = "$2" ] && [ "$h" = "${4:-$1}" ] || continue
    total=$((total + 1))
    if [ "$st" = ok ]; then n=$((n + 1))
    elif [ -z "$why" ]; then problem "$1 has no $3 $name at $path"; fi
  done
  got="$n/$total"
}

line() { printf '%-12s %s\n' "$1" "$2"; }

# check_<harness>: set `got` to the harness's counts.
check_claude() {
  count_targets claude skill skill; s="$got"
  count_targets claude agent subagent; a="$got"
  count_targets claude hook hook; g="$got"
  count_targets claude rules rules; r="$got"
  got="skills $s · subagents $a · hooks $g · rules $r"
}

check_codex() {
  count_targets codex skill skill shared; s="$got"
  count_targets codex agent subagent; a="$got"
  count_targets codex hook hook; g="$got"
  count_targets codex rules rules; r="$got"
  got="skills $s · subagents $a · hooks $g · rules $r"
}

# Antigravity, and each private folder T3 runs it from. Antigravity reads the
# hooks.json of every plugin in its plugins folder, and link.sh's status
# lines name each T3 folder. It has no subagents: it runs only in T3, which
# starts each helper on its try list.
check_antigravity() {
  local t st kind h name path folder why gemini="" gemini_ok=""
  count_targets antigravity skill skill; s="$got"
  count_targets antigravity hook hook; g="$got"
  count_targets antigravity rules rules; r="${got%/*}"; rt="${got#*/}"
  # link.sh prints its rules line after the T3 plugins lines, so it is read first.
  for t in ${targets[@]+"${targets[@]}"}; do
    IFS=$'\t' read -r st kind h name path folder why <<< "$t"
    [ "$kind" = rules ] && [ "$h" = antigravity ] || continue
    gemini="$path"; [ "$st" != ok ] || gemini_ok=1
  done
  for t in ${targets[@]+"${targets[@]}"}; do
    IFS=$'\t' read -r st kind h name path folder why <<< "$t"
    [ "$kind" = plugins ] || continue
    d="$folder"; rt=$((rt + 1))
    # A T3 link loads the rules only through GEMINI.md, whose problem is named above.
    if [ -L "$d/GEMINI.md" ] && [ "$(readlink "$d/GEMINI.md")" = "$gemini" ]; then
      if [ -n "$gemini_ok" ]; then r=$((r + 1)); fi
    else problem "antigravity rules: $d has no GEMINI.md link: T3 makes it at the next Antigravity chat"; fi
  done
  got="skills $s · hooks $g · rules $r/$rt"
}

# harness <name> <cli>: the harness's report line, or skipped when its CLI is
# not on PATH, since a harness the machine lacks is no failure.
report=(); absent=()
harness() {
  if command -v "$2" >/dev/null 2>&1; then "check_$1"
  else got="skipped: not installed"; absent+=("$1"); fi
  report+=("$(line "$1" "$got")")
}
harness claude claude
harness codex codex
harness antigravity agy

is_absent() {
  local x
  for x in ${absent[@]+"${absent[@]}"}; do [ "$x" = "$1" ] && return 0; done
  return 1
}

# Each target link.sh could not own is a problem, unless it belongs to a
# harness this machine does not have. No harness owns the shared skills folder.
# An agent link.sh cannot render gives the same why for each harness, so a
# why already named is not named again.
for t in ${targets[@]+"${targets[@]}"}; do
  IFS=$'\t' read -r st kind h name path folder why <<< "$t"
  [ -n "$why" ] && ! is_absent "$h" || continue
  l="problem: $(tilde "$why")"
  for x in ${link_problems[@]+"${link_problems[@]}"}; do [ "$x" = "$l" ] && continue 2; done
  link_problems+=("$l")
done

notes=()
# note <line>: add a skip line once.
note() {
  local n
  for n in ${notes[@]+"${notes[@]}"}; do [ "$n" = "$1" ] && return 0; done
  notes+=("$1")
}

# t3_id <company>: the T3 provider of a company, and its name in the report.
# Returns 1 for a company with no T3 provider here.
t3_id() {
  case "$1" in
    claude) id=claudeAgent; name=Claude ;;
    codex) id=codex; name=Codex ;;
    antigravity) id=antigravity; name=Antigravity ;;
    *) return 1 ;;
  esac
}

# t3_on <id>: whether T3 has the provider and it is on. No `enabled` key
# means on.
t3_on() {
  [ "$(jq -r --arg id "$1" '.providerInstances[$id] | if . != null and .enabled != false then "on" else "off" end' \
    "$HOME/.t3/userdata/settings.json" 2>/dev/null)" = on ]
}

# offers <list file> <model>: whether the list holds the model.
offers() { jq -e --arg m "$2" 'any(.models[]?; .slug == $m)' "$1" >/dev/null 2>&1; }

# The companies core/subagents/model-tiers.md marks in use. A try order of a
# main harness in use may reach only them; every company's models are checked,
# in use or not, so a stale model shows before its company is turned on.
in_use=" $(bash "$root/core/subagents/agents.sh" in-use | tr '\n' ' ')"
used() { case "$in_use" in *" $1 "*) return 0 ;; esac; return 1; }

for h in claude codex antigravity; do
  used "$h" || continue
  while read -r tier chk company _; do
    used "$company" || problem "core/subagents/model-tiers.md: try order $tier $chk for $h reaches $company, which is not in use"
  done < <(bash "$root/core/subagents/agents.sh" orders "$h")
done

# Models: each company and model the try orders of any main harness reach,
# checked once. Claude's against T3's Claude list, Codex's against Codex's own
# list, Antigravity's against T3's list for it while T3 has it on.
checked=" "
for h in claude codex antigravity; do
  while read -r tier chk company model _; do
    case "$checked" in *" $company/$model "*) continue ;; esac
    checked="$checked$company/$model "
    t3_id "$company" || { problem "core/subagents/model-tiers.md: $company has no T3 provider in sync-harnesses.sh, so its models are not checked"; continue; }
    case "$company" in
      claude) list="$HOME/.t3/caches/$id.json"; source="T3 Claude" ;;
      codex) list="$HOME/.codex/models_cache.json"; source=Codex ;;
      *) if ! t3_on "$id"; then note "skip: $name is off in T3, so its models are not checked"; continue; fi
         list="$HOME/.t3/caches/$id.json"; source="T3 $name" ;;
    esac
    if [ ! -f "$list" ]; then note "skip: no model list at $(tilde "$list"), so $source models are not checked"; continue; fi
    offers "$list" "$model" || problem "core/subagents/model-tiers.md: $source does not offer $model"
  done < <(bash "$root/core/subagents/agents.sh" orders "$h")
done

printf '%s\n' "${report[@]}"
for p in ${fixed[@]+"${fixed[@]}"} ${problems[@]+"${problems[@]}"} ${link_problems[@]+"${link_problems[@]}"} ${notes[@]+"${notes[@]}"}; do
  printf '%s\n' "$p"
done
[ ${#problems[@]} -eq 0 ] && [ ${#link_problems[@]} -eq 0 ]
