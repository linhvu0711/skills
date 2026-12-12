#!/usr/bin/env bash
# link.sh: link every skill and skill agent in this repo into the local
# folders, so a new or renamed one works with no step by hand. The
# post-commit, post-checkout, post-merge, and post-rewrite hooks run it.
#
#   link.sh
#   link.sh --status
#   link.sh --codex-rules
#
# The folders are ~/.agents/skills, where each skill
# links to skills/<name>/ here, ~/.claude/skills
# and ~/.gemini/config/skills, Antigravity's
# global skills folder, where each skill links to its link in the first
# folder. Each skill agent, skills/<name>/agents/<agent>.md, and each shared
# agent, the explorer and the runner in agents/<agent>.md, becomes a file per
# harness, on the last try of its try list for that harness, written by
# core/subagents/agents.sh:
# ~/.claude/agents/<agent>.md for Claude Code and
# ~/.codex/agents/<agent>.toml for Codex. Antigravity
# gets no agent file: it runs only inside T3, which starts each helper on its
# try list. Only `.md` files in agents/ count, so a Codex openai.yaml
# stays out. Each file it writes starts with a mark that names its source; a file it wrote whose source is gone, and
# a link it made that now points to nothing, after a rename or delete, is
# removed. A name already taken by something else stays as it is.
#
# An earlier version wrote a "skills" Antigravity plugin in
# ~/.gemini/config/plugins/skills/. Its agent
# files with the mark, its plugin.json with the words it wrote, and the
# subagent-gate key of its hooks.json are removed; a file or key of the
# user's own there stays.
#
# It also wires every hook in hooks/. For each hook line of hooks/<name>.sh,
# read by scripts/hook-lines.sh, it writes one entry in
# ~/.claude/settings.json for claude, or
# ~/.codex/hooks.json for codex, that runs
# `bash '<repo>/hooks/<name>.sh' <harness>` with the line's match and time
# limit. Each hook line for antigravity becomes an entry in
# ~/.gemini/config/plugins/skills-hooks/hooks.json,
# a plugin it writes whole with plugin.json and run-hook.sh, since Antigravity
# runs a plugin hook from inside the plugin. run-hook.sh runs
# `bash '<repo>/hooks/<name>.sh' antigravity` and carries the mark; a
# skills-hooks folder without it stays as it is, with a skip: line. With no
# antigravity hook line, a plugin it wrote is removed. A hooks.json there that
# is not JSON is stale, and --status gives the reason; the plugin is this
# script's own, so fix writes it again. In the claude and
# codex files it owns each entry whose command runs a file in hooks/, or a
# file named as a hook there, so an entry with an old path is replaced in its
# place; it removes an owned entry that no hook line asks for, and leaves
# every other key and hook. A file it cannot read as JSON stays as it is,
# with a skip: line. A file it cannot write stays as it is too, with a
# skip: line.
#
# Each folder under ~/.t3/userdata/providers/antigravity,
# a private Antigravity home T3 Code keeps, gets config/plugins, a link to
# ~/.gemini/config/plugins, made when missing,
# so a chat T3 starts sees the same plugins as a terminal chat.
#
# It also writes each harness's rules file from rules/:
# ~/.claude/CLAUDE.md imports rules/shared.md and
# rules/claude.md, ~/.gemini/GEMINI.md
# includes rules/shared.md, and ~/.codex/AGENTS.md
# holds a copy of rules/shared.md and rules/codex.md, since Codex cannot
# include a file. Each loads rules/<harness>.md only when it exists. Each
# starts with the mark. A file without the mark that holds text stays as it
# is, with a skip: line. --codex-rules writes the Codex rules file alone, by
# the same rules; the Codex start hook, hooks/codex-rules.sh, runs it.
#
# Run in a linked worktree, it does nothing: the links point to the main
# checkout.
#
# Exit 0, with `linked <link>`, `unlinked <link>`, `wrote <file>`,
# `removed <file>`, or `skip: <why>` per change and nothing when all are good.
# With no T3 Antigravity folder, `skip: no T3 Antigravity folder in <folder>`
# on every run.
#
# --status writes nothing and prints one line per target, its fields joined
# by a tab: `<state> <kind> <harness> <name> <path> <folder>`, the state `ok`,
# `missing`, or `stale`, the kind `skill`, `agent`, `hook`, `plugins`, or
# `rules`, the harness `shared` for the first skills folder, and the folder
# that holds it: a skills or agents folder, a hook file's folder,
# a T3 Antigravity folder, or a rules file's folder. A `rules` line's name is
# the file's name. A `hook` line is one hook entry, its name the hook
# file's name without .sh; an owned entry that no hook line asks for is
# `stale`. A target something else
# holds, and each file of an agent that agents.sh cannot render, adds, as a
# seventh field, the words its `skip:` line gives; a plugin hooks.json that is
# not JSON adds why it is stale. Any other argument: the
# usage line on stderr, exit 64.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$here/../core/die.sh"

case "$#:${1:-}" in
  0:) visit=fix ;;
  1:--status) visit=record ;;
  1:--codex-rules) visit=codex_rules ;;
  *) die_usage 'usage: link.sh [--status | --codex-rules]' ;;
esac

repo="$(git -C "$here/.." rev-parse --show-toplevel)"
git_dir="$(cd "$(git -C "$repo" rev-parse --path-format=absolute --git-dir)" && pwd -P)"
common_dir="$(cd "$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir)" && pwd -P)"
[ "$git_dir" = "$common_dir" ] || exit 0
command -v jq >/dev/null || die "link.sh needs jq to read and write hook files; install it, as with brew install jq or apt install jq"

agents="$HOME/.agents/skills"
claude="$HOME/.claude/skills"
claude_agents="$HOME/.claude/agents"
codex_agents="$HOME/.codex/agents"
antigravity="$HOME/.gemini/config/skills"
plugins="$HOME/.gemini/config/plugins"
t3="$HOME/.t3/userdata/providers/antigravity"
claude_settings="$HOME/.claude/settings.json"
codex_hooks="$HOME/.codex/hooks.json"
claude_rules="$HOME/.claude/CLAUDE.md"
codex_rules="$HOME/.codex/AGENTS.md"
gemini_rules="$HOME/.gemini/GEMINI.md"
hooks_dir="$repo/hooks"
scratch="$(mktemp -d)"; tmps=(); trap 'rm -rf "$scratch" ${tmps[@]+"${tmps[@]}"}' EXIT

# unlink_dead <folder> <target>...: remove each link in the folder that points
# to no file and whose target is one of the targets plus its name.
unlink_dead() {
  local dir="$1" l n p; shift
  for l in "$dir"/*; do
    [ -L "$l" ] && [ ! -e "$l" ] || continue
    n="$(basename "$l")"
    for p in "$@"; do
      if [ "$(readlink "$l")" = "$p/$n" ]; then
        rm "$l"; printf 'unlinked %s\n' "$l"; break
      fi
    done
  done
}

# link_state <folder> <name> <target> [<own>]: set st to the state of the
# folder's link for the name, and why to what holds it when something else
# does. <own> is one more target that unlink_dead takes as this script's.
link_state() {
  local l="$1/$2" t; why=""
  if [ ! -e "$l" ] && [ ! -L "$l" ]; then st=missing
  elif [ ! -e "$l" ]; then
    st=stale; t="$(readlink "$l")"
    if [ "$t" != "$3" ] && [ "$t" != "${4-$3}" ]; then why="$l is a link to nothing, not made here"; fi
  elif ! [ "$l" -ef "$3" ]; then st=stale; why="$l is not this repo's $2"
  else st=ok; fi
}

# mark <source>: the words that mark a file as one this script wrote from
# <source>, a path in the repo.
mark() { printf 'Made by scripts/link.sh from %s. Edit that file, not this one.' "$1"; }

# made_from <path>: the source a file this script wrote names in its mark, or
# nothing for any other file or link.
made_from() {
  [ -f "$1" ] && [ ! -L "$1" ] || return 0
  head -n 2 "$1" | sed -n 's/^# Made by scripts\/link\.sh from \(.*\)\. Edit that file, not this one\.$/\1/p'
}

# put_state <path> <want>: set st to the state of the path against the file it
# should match, and why to what holds it when something else does. A file
# with no mark that holds only white space holds nothing of anyone's, so it is
# stale with no why, and fix writes over it.
put_state() {
  why=""
  if [ ! -e "$1" ] && [ ! -L "$1" ]; then st=missing
  elif [ -z "$(made_from "$1")" ]; then
    st=stale
    if [ -L "$1" ] || [ ! -f "$1" ] || [ -n "$(tr -d '[:space:]' < "$1")" ]; then why="$1 is not this repo's $(basename "$1")"; fi
  elif cmp -s "$2" "$1"; then st=ok
  else st=stale; fi
}

# sweep <folder> <glob>: remove each file there that this script wrote from a
# source the repo no longer has.
sweep() {
  local f s
  for f in "$1"/$2; do
    s="$(made_from "$f")"
    [ -n "$s" ] && [ ! -e "$repo/$s" ] || continue
    rm "$f"; printf 'removed %s\n' "$f"
  done
}

# drop_old_plugin: remove the "skills" Antigravity plugin an earlier version
# wrote: each agent file with this script's mark, the plugin.json that holds
# exactly the words it wrote, which has no mark since it is strict JSON, and
# the subagent-gate key of its hooks.json, the file too when no other key is
# left. A file or key of the user's own stays.
drop_old_plugin() {
  local d="$plugins/skills" f t
  for f in "$d"/agents/*.md; do
    [ -n "$(made_from "$f")" ] || continue
    rm "$f"; printf 'removed %s\n' "$f"
  done
  f="$d/plugin.json"
  if [ -f "$f" ] && [ ! -L "$f" ] && [ "$(cat "$f")" = '{
  "name": "skills",
  "description": "The skill agents of the skills repo, written by its scripts/link.sh."
}' ]; then
    rm "$f"; printf 'removed %s\n' "$f"
  fi
  f="$d/hooks.json"
  if [ -f "$f" ] && [ ! -L "$f" ] && jq -e 'has("subagent-gate")' "$f" >/dev/null 2>&1; then
    if jq -e 'keys == ["subagent-gate"]' "$f" >/dev/null; then
      rm "$f"; printf 'removed %s\n' "$f"
    else
      t="$(mktemp "$d/.hooks.json.XXXXXX")"; tmps+=("$t")
      jq 'del(.["subagent-gate"])' "$f" > "$t"; mv "$t" "$f"; printf 'wrote %s\n' "$f"
    fi
  fi
  rmdir "$d/agents" "$d" 2>/dev/null || true
}

# agent_folder <harness>: the folder the harness's agent files sit in.
agent_folder() {
  case "$1" in
    claude) printf '%s' "$claude_agents" ;;
    codex) printf '%s' "$codex_agents" ;;
  esac
}

# agent_path <harness> <name>: the harness's file for the agent.
agent_path() {
  case "$1" in
    claude) printf '%s/%s.md' "$claude_agents" "$2" ;;
    codex) printf '%s/%s.toml' "$codex_agents" "$2" ;;
  esac
}

# owned_jq: the jq defs for a hook command this script owns, with $e holding
# hooks, the repo's hooks/ folder, and names, the name of each hook in it. A
# command is owned when a word of it, read as the shell reads it, is a path in
# that folder or ends in /<name>.sh, so an entry with an old path, or a path
# with a space, is owned too.
owned_jq='
  def words: [(.command // "") | scan("(?:\u0027[^\u0027]*\u0027|\"(?:[^\"\\\\]|\\\\.)*\"|\\\\.|[^\\s\u0027\"\\\\])+")
    | [scan("\u0027([^\u0027]*)\u0027|\"((?:[^\"\\\\]|\\\\.)*)\"|\\\\(.)|([^\\s\u0027\"\\\\])")
      | if .[0] != null then .[0] elif .[1] != null then (.[1] | gsub("\\\\(?<c>[\"\\\\$`])"; .c))
        elif .[2] != null then .[2] else .[3] end]
    | join("")];
  def own_word: [words[] | select(startswith($e.hooks + "/")
    or (. as $w | any($e.names[]; . as $n | $w | endswith("/" + $n + ".sh"))))] | first;
  def owned: own_word != null;
  def name: own_word | split("/") | last | rtrimstr(".sh");
  def hook_proj($n): [(.hooks // {}) | to_entries[] | .key as $ev | .value[]?
    | select(any(.hooks[]?; owned and name == $n)) | {ev: $ev, m: .matcher, h: .hooks}];'

# settings_jq: the settings file with each owned entry as the hook lines in
# $e.want ask. A group that runs one hook alone becomes that hook's wanted
# group in its place, since Codex keys its trust on the group, and any other
# owned group goes; a group with commands of the user's own keeps only those.
# The wanted groups not placed go last, and an event left empty goes.
settings_jq='
  (.hooks // {}) as $old
  | ([$old | keys[]] + [$e.want[].event] | unique) as $evs
  | (reduce $evs[] as $ev ({};
      ($e.want | map(select(.event == $ev))) as $w
      | (reduce ($old[$ev] // [])[] as $g ({out: [], placed: []};
          ($g.hooks // []) as $hs
          | if ($hs | length) > 0 and ($hs | all(owned)) then
              ([$hs[] | name] | unique) as $ns
              | if ($ns | length) == 1 and any($w[]; .name == $ns[0]) and (any(.placed[]; . == $ns[0]) | not)
                then .out += [$w[] | select(.name == $ns[0]) | .group] | .placed += [$ns[0]]
                else . end
            elif any($hs[]; owned) then .out += [$g | .hooks |= map(select(owned | not))]
            else .out += [$g] end)) as $r
      | ($r.out + [$w[] | select(.name as $n | any($r.placed[]; . == $n) | not) | .group]) as $list
      | if ($list | length) > 0 then .[$ev] = $list else . end)) as $new
  | if $new == {} and (has("hooks") | not) then . else .hooks = $new end'

# hook_names: the name of each hook, hooks/<name>.sh, as a JSON array.
hook_names() {
  local f
  for f in "$hooks_dir"/*.sh; do [ -f "$f" ] && basename "$f" .sh; done | jq -R . | jq -sc .
}

# wanted <harness>: the entries the hook lines ask of the harness, in file
# order then line order, as a JSON array of {event, name, group}.
wanted() {
  local f n hh ev m t
  for f in "$hooks_dir"/*.sh; do
    [ -f "$f" ] || continue
    n="$(basename "$f" .sh)"
    # A tab is white space to read, so two tabs around an empty match would
    # merge; the unit separator is not.
    while IFS=$'\x1f' read -r hh ev m t; do
      [ "$hh" = "$1" ] || continue
      jq -cn --arg ev "$ev" --arg n "$n" --arg m "$m" --arg t "$t" --arg c "bash '$f' $1" \
        '{event: $ev, name: $n, group: ((if $m == "" then {} else {matcher: $m} end)
          + {hooks: [{type: "command", command: $c, timeout: ($t | tonumber)}]})}'
    done < <(bash "$here/hook-lines.sh" list < "$f" | tr '\t' '\037')
  done | jq -sc .
}

# hook_store <visit> <harness>: the harness's settings file as one target:
# hook_states holds one state per hook for --status, each stale when the file
# is not JSON, and st is stale when one of them is not ok, so fix writes the
# file once.
hook_store() {
  local e f old t
  kind=hook; h="$2"; why=""; stale_why=""
  case "$h" in claude) path="$claude_settings" ;; codex) path="$codex_hooks" ;; esac
  name="$(basename "$path")"; folder="$(dirname "$path")"; want="$scratch/$h-hooks.json"
  e="$(jq -cn --argjson w "$(wanted "$h")" --argjson n "$(hook_names)" --arg d "$hooks_dir" '{want: $w, names: $n, hooks: $d}')"
  # A link is read through to its target, so a settings file kept in a
  # dotfiles folder stays linked when fix writes it.
  f="$path"; old='{}'
  if [ -L "$f" ] && t="$(realpath "$f" 2>/dev/null)"; then f="$t"; fi
  if [ -e "$f" ]; then old="$(jq . "$f" 2>/dev/null)" || { old='{}'; why="$f is not JSON"; }; fi
  # With why set, want is built from {}; fix skips the file then, so it is
  # never written.
  jq --argjson e "$e" "$owned_jq $settings_jq" <<<"$old" > "$want"
  hook_states="$(jq -r --argjson e "$e" --slurpfile w "$want" --arg broken "$why" "$owned_jq"'
    . as $old | $w[0] as $new
    | ([$e.want[].name] | reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end)) as $wn
    | ([(.hooks // {})[][]?.hooks[]? | select(owned) | name] | unique - $wn) as $extra
    | ($wn[] | . as $n | ($old | hook_proj($n)) as $a | ($new | hook_proj($n)) as $b
        | [if $broken != "" then "stale" elif $a == $b then "ok" elif $a == [] then "missing" else "stale" end, $n]),
      ($extra[] | ["stale", .])
    | @tsv' <<<"$old")"
  hook_file_state; "$1"
}

# hook_file_state: set st for the hook file the pass is on from hook_states:
# ok when each hook in it is ok, else stale, so fix writes the file when
# --status shows a hook that is not ok.
hook_file_state() {
  st=ok
  if [ -n "$hook_states" ] && grep -qv $'^ok\t' <<<"$hook_states"; then st=stale; fi
}

# plugin_files: write to $scratch/skills-hooks/ each file the skills-hooks
# plugin should hold for the antigravity hook lines in $1, with its mode. That
# folder is the one list of the plugin's files.
plugin_files() {
  local d="$scratch/skills-hooks"
  mkdir -p "$d"
  printf '%s\n' '{' '  "name": "skills-hooks",' '  "description": "The hooks of the skills repo, written by its scripts/link.sh from hooks/."' '}' > "$d/plugin.json"
  printf '%s\n' '#!/usr/bin/env bash' "# $(mark hooks)" \
    '# Antigravity runs a plugin hook from its own folder, so this hands the event to the hook in the repo.' \
    "exec bash '$hooks_dir/'\"\$1\"'.sh' antigravity" > "$d/run-hook.sh"
  chmod 755 "$d/run-hook.sh"
  jq --argjson w "$1" -n '{"skills-hooks": (reduce $w[] as $x ({};
    ($x.group.hooks[0].timeout) as $t | ("./run-hook.sh " + $x.name) as $c
    | .[$x.event] += [if $x.event == "PreToolUse" or $x.event == "PostToolUse"
        then ($x.group | if has("matcher") then {matcher} else {} end) + {hooks: [{command: $c, timeout: $t}]}
        else {command: $c, timeout: $t} end]))}' > "$d/hooks.json"
}

# stale_parts: print the name of each file of the skills-hooks plugin, as
# plugin_files wrote it to $scratch/skills-hooks, that the plugin on disk
# lacks, holds other text in, or holds without the run bit the scratch file
# has.
stale_parts() {
  local f n d="$plugins/skills-hooks"
  for f in "$scratch/skills-hooks"/*; do
    n="$(basename "$f")"
    if ! cmp -s "$f" "$d/$n" || { [ -x "$f" ] && [ ! -x "$d/$n" ]; }; then printf '%s\n' "$n"; fi
  done
}

# render_rules <harness>: print the rules file the harness should have: the
# mark, then rules/shared.md, then rules/<harness>.md when it exists. Claude
# Code imports each by path, Antigravity includes each, and Codex, which
# cannot include a file, gets their text. Exit 1 with nothing printed when
# rules/shared.md cannot be read.
render_rules() {
  local d="$repo/rules" f
  [ -f "$d/shared.md" ] && [ -r "$d/shared.md" ] || return 1
  printf '# %s\n\n' "$(mark rules)"
  for f in "$d/shared.md" "$d/$1.md"; do
    [ -f "$f" ] || continue
    case "$1" in
      claude) printf '@%s\n' "$f" ;;
      antigravity) printf '@[%s rules](%s)\n' "$(basename "$f" .md)" "$f" ;;
      codex) [ "$f" = "$d/shared.md" ] || printf '\n'; cat "$f" ;;
    esac
  done
}

# rules_target <visit> <harness>: the harness's rules file, written whole
# from rules/ and owned by its mark, as an agent file is.
rules_target() {
  kind=rules; h="$2"
  case "$h" in claude) path="$claude_rules" ;; codex) path="$codex_rules" ;; antigravity) path="$gemini_rules" ;; esac
  name="$(basename "$path")"; folder="$(dirname "$path")"; want="$scratch/$h-rules"; why=""
  if render_rules "$h" > "$want"; then
    put_state "$path" "$want"
  else
    why="$repo/rules/shared.md is missing"
    if [ -e "$path" ] || [ -L "$path" ]; then st=stale; else st=missing; fi
  fi
  "$1"
}

# plugin_store <visit>: the antigravity hook entries, in the skills-hooks
# plugin this script writes whole, since Antigravity runs a plugin hook only
# from inside the plugin. One target, as hook_store gives: hook_states holds
# one state per hook, each stale when the plugin is not this repo's or its
# hooks.json is not JSON, and st one for the plugin. want is the plugin's
# files in scratch, or empty when no hook line asks for the plugin, so fix
# removes it. A plugin of ours that no hook line asks for is stale as a whole,
# so fix removes it, and --status names it skills-hooks when its hooks.json
# names no hook.
plugin_store() {
  local d="$plugins/skills-hooks" w ours="" same="" old
  kind=hook; h=antigravity; name=skills-hooks; path="$d/hooks.json"; folder="$plugins"; why=""; stale_why=""
  w="$(wanted antigravity)"; plugin_files "$w"
  want="$scratch/skills-hooks"; [ "$w" != '[]' ] || want=""
  [ -z "$(made_from "$d/run-hook.sh")" ] || ours=1
  if [ -z "$ours" ] && { [ -e "$d" ] || [ -L "$d" ]; }; then why="$d is not this repo's skills-hooks plugin"; fi
  [ -n "$(stale_parts)" ] || same=1
  old='{}'
  if [ -z "$why" ] && [ -e "$d/hooks.json" ]; then old="$(jq -c . "$d/hooks.json" 2>/dev/null)" || { old='{}'; stale_why="$d/hooks.json is not JSON"; }; fi
  # A hooks.json that is JSON but not an object fails the program: it gives no
  # hook, and set -e does not stop the run.
  hook_states="$(jq -rn --argjson old "$old" --slurpfile new "$scratch/skills-hooks/hooks.json" --argjson w "$w" --arg same "$same" --arg broken "${why:-$stale_why}" '
    def proj($n): [(.["skills-hooks"] // {}) | to_entries[] | .key as $ev | .value[]?
      | select((.command // .hooks[0].command) == "./run-hook.sh " + $n) | {ev: $ev, e: .}];
    def names: [(.["skills-hooks"] // {})[][]? | (.command // .hooks[0].command // "") | select(startswith("./run-hook.sh ")) | ltrimstr("./run-hook.sh ")];
    ([$w[].name] | reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end)) as $wn
    | ($wn[] | . as $n | ($old | proj($n)) as $a | ($new[0] | proj($n)) as $b
        | [if $broken != "" then "stale" elif $a == [] then "missing" elif $a == $b and $same == "1" then "ok" else "stale" end, $n]),
      (($old | names | unique) - $wn | .[] | ["stale", .])
    | @tsv')" || hook_states=""
  hook_file_state; [ -n "$want" ] || [ -z "$ours" ] || st=stale; "$1"
}

# each_target <visit>: work out the state of every target, in order, and call
# <visit> on each with st, kind, h, name, path, folder, and why set, and want:
# the link's target for a skill or plugins target, else a scratch file that
# holds what the target should hold. A hook file also sets hook_states, one
# <state><TAB><name> line per hook in it or asked of it, and stale_why, why the
# file is stale when fix still writes it. folder is the one that holds
# the target, so a reader finds it without cutting the path.
each_target() {
  local f n src err shared d own
  kind=skill
  for f in "$repo"/skills/*/SKILL.md; do
    [ -f "$f" ] || continue
    n="$(basename "$(dirname "$f")")"; name="$n"
    h=shared; path="$agents/$n"; folder="$agents"; want="$repo/skills/$n"
    link_state "$agents" "$n" "$want"; shared="$st"; "$1"
    for h in claude antigravity; do
      if [ "$h" = claude ]; then d="$claude"; own="../../.agents/skills/$n"; else d="$antigravity"; own="$agents/$n"; fi
      path="$d/$n"; folder="$d"; want="$agents/$n"
      link_state "$d" "$n" "$want" "$own"
      # A link to a shared link that is not this repo's reaches no skill. It
      # keeps its own why, so a folder of the user's own here is named too.
      if [ "$shared" = stale ]; then st=stale; fi
      "$1"
    done
  done

  kind=agent
  for f in "$repo"/skills/*/agents/*.md "$repo"/agents/*.md; do
    [ -f "$f" ] || continue
    src="${f#"$repo"/}"; name="$(basename "$f" .md)"
    # Each harness renders on its own try list, so one may fail while the
    # other renders.
    for h in claude codex; do
      path="$(agent_path "$h" "$name")"; folder="$(agent_folder "$h")"; want="$scratch/$h-$name"
      if err="$(bash "$repo/core/subagents/agents.sh" render "$h" "$(mark "$src")" < "$f" 2>&1 >"$want")"; then
        put_state "$path" "$want"
      else
        want=""; why="$src:$err"
        if [ -e "$path" ] || [ -L "$path" ]; then st=stale; else st=missing; fi
      fi
      "$1"
    done
  done

  hook_store "$1" claude
  hook_store "$1" codex
  plugin_store "$1"

  # T3 runs Antigravity with a private home, so its chats see no plugin until
  # each private folder's config/plugins points at the real one.
  kind=plugins; h=antigravity; name=plugins; want="$plugins"
  for d in "$t3"/*/; do
    [ -d "$d" ] || continue
    d="${d%/}"; path="$d/config/plugins"; folder="$d"
    link_state "$d/config" plugins "$plugins"; "$1"
  done

  for h in claude codex antigravity; do rules_target "$1" "$h"; done
}

# record: the --status lines of the target the pass is on: one line, or one
# line per hook of a hook file, each with the file's why, or its stale_why. A
# hook file that is not ok and holds no hook gets one line under its own name.
record() {
  local s n
  if [ "$kind" != hook ]; then status_line "$st" "$name" "$why"; return 0; fi
  if [ -z "$hook_states" ]; then [ "$st" = ok ] || status_line "$st" "$name" "${why:-$stale_why}"; return 0; fi
  while IFS=$'\t' read -r s n; do status_line "$s" "$n" "${why:-$stale_why}"; done <<<"$hook_states"
}

# status_line <state> <name> <more>: one --status line of the target the pass
# is on, its fields joined by a tab, with <more> as a seventh field when it
# holds text.
status_line() {
  local IFS=$'\t'
  set -- "$1" "$kind" "$h" "$2" "$path" "$folder" "$3"
  [ -n "$7" ] || set -- "${@:1:6}"
  printf '%s\n' "$*"
}

# write_file <to> <want> [<mode>]: put the want file's text at <to>, through a
# link to its target, by a temp file in the same folder and a mv. A file it
# cannot write stays as it is, with a skip: line, and the run goes on; the
# EXIT trap removes a temp file left behind.
write_file() {
  local to="$1" t
  if [ -L "$to" ] && t="$(realpath "$to" 2>/dev/null)"; then to="$t"; fi
  if mkdir -p "$(dirname "$to")" 2>/dev/null \
     && t="$(mktemp "$(dirname "$to")/.$(basename "$to").XXXXXX" 2>/dev/null)" && tmps+=("$t") \
     && cat "$2" > "$t" && { [ -z "${3:-}" ] || chmod "$3" "$t"; } && mv "$t" "$to" 2>/dev/null; then
    printf 'wrote %s\n' "$to"
  else
    printf 'skip: cannot write %s\n' "$to" >&2
  fi
}

# put_plugin: make the skills-hooks plugin, the folder of path, hold each file
# stale_parts names, or remove each of its files when want is empty.
put_plugin() {
  local d f; d="$(dirname "$path")"
  if [ -z "$want" ]; then
    for f in "$scratch/skills-hooks"/*; do rm -f "$d/$(basename "$f")"; done
    rmdir "$d" 2>/dev/null || true
    printf 'removed %s\n' "$d"; return 0
  fi
  while IFS= read -r f; do
    write_file "$d/$f" "$want/$f" "$([ -x "$want/$f" ] && echo 755)"
  done < <(stale_parts)
}

# fix: make the target the pass is on hold what the repo wants, or say on
# stderr what holds it. An agent agents.sh cannot render gives one why for
# each harness, so a why just said is not said again.
said=""
fix() {
  [ "$st" != ok ] || return 0
  if [ -n "$why" ]; then
    [ "$why" = "$said" ] || printf 'skip: %s\n' "$why" >&2
    said="$why"; return 0
  fi
  case "$kind" in
    skill|plugins)
      [ "$st" = missing ] || return 0
      mkdir -p "$(dirname "$path")"; ln -s "$want" "$path"; printf 'linked %s\n' "$path" ;;
    hook)
      if [ "$h" = antigravity ]; then put_plugin; else write_file "$path" "$want"; fi ;;
    *) write_file "$path" "$want" ;;
  esac
}

if [ "$visit" = codex_rules ]; then rules_target fix codex; exit 0; fi

if [ "$visit" = fix ]; then
  mkdir -p "$agents" "$claude" "$claude_agents" "$codex_agents" "$antigravity" "$plugins"
  unlink_dead "$agents" "$repo/skills"
  unlink_dead "$claude" "$agents" "../../.agents/skills"
  unlink_dead "$antigravity" "$agents"
  sweep "$claude_agents" '*.md'
  sweep "$codex_agents" '*.toml'
  drop_old_plugin
fi
each_target "$visit"
if [ "$visit" = fix ]; then
  found=0
  for d in "$t3"/*/; do if [ -d "$d" ]; then found=1; fi; done
  [ "$found" = 1 ] || printf 'skip: no T3 Antigravity folder in %s\n' "$t3" >&2
fi
exit 0
