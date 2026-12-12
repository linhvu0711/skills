# stack.sh: the Stack's git work and GitHub calls for a ship-stack Run of
# orchestrate.sh. orchestrate.sh sources it; it defines functions and runs
# nothing. Each function reads the run's state in S and the script's fixed
# values, as orchestrate.sh's own functions do, takes what else it reads as
# arguments, and prints what it sets as one JSON value; one that changes S
# prints the new S as `state`, and its caller stores it. orchestrate.sh runs
# a step that prints JSON through run_step, which turns set -e back on in its
# $( ); stack_pass runs stack_send the same way by hand. A step stops with
# die.
# No EXIT trap, since this file is sourced, see docs/adr/0051-a-sourced-helper-sets-no-trap.md

# stack_default: the repo's default branch, from GitHub.
stack_default() {
  gh_out repo view "$slug" --json defaultBranchRef -q .defaultBranchRef.name || die "gh could not name the default branch: $err"
  printf '%s\n' "$out"
}

# stack_fetch <checkout> <branch>...: each branch fetched into its origin
# tracking ref; 1 when the fetch fails.
stack_fetch() {
  local path="$1" b specs=()
  shift
  for b in "$@"; do specs+=("+refs/heads/$b:refs/remotes/origin/$b"); done
  GIT_TERMINAL_PROMPT=0 git -C "$path" fetch -q --no-write-fetch-head origin "${specs[@]}" 2>"$errf"
}

# stack_place <ref> <worktree> <branch>: the Place step, run under the run's
# lock. The Top is the last Layer's branch, or the default branch while the
# Stack is empty; a ref that has its Place already keeps its own base. A
# branch that sits on the Top is pushed and becomes the new Layer, and the
# answer is `BASE <top>`; else the answer is `MOVE <top>`, and nothing is
# pushed. Prints {state, answer}.
stack_place() {
  local ref="$1" wt="$2" branch="$3" top placed on state="$S"
  placed="$(jq -r --arg r "$ref" '[.stack.layers[] | select(.ref == $r)] | first | .base // empty' <<<"$S")"
  top="${placed:-$(jq -r '.stack.layers | last | .branch // empty' <<<"$S")}"
  [ -n "$top" ] || top="$(stack_default)"
  GIT_TERMINAL_PROMPT=0 git -C "$wt" fetch -q origin "+refs/heads/$top:refs/remotes/origin/$top" 2>"$errf" \
    || die "could not fetch $top: $(tail -1 "$errf")"
  if ! git -C "$wt" merge-base --is-ancestor "origin/$top" HEAD; then
    jq -cn --argjson state "$S" --arg a "MOVE $top" '{state: $state, answer: $a}'; return
  fi
  GIT_TERMINAL_PROMPT=0 git -C "$wt" push -q --force-with-lease -u origin "$branch" 2>"$errf" \
    || die "could not push $branch: $(tail -1 "$errf")"
  if [ -z "$placed" ]; then
    on="$(git -C "$wt" rev-parse "origin/$top")"
    state="$(jq -c --arg r "$ref" --arg b "$branch" --arg t "$top" --arg on "$on" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
      '.stack.layers += [{ref: $r, branch: $b, base: $t, on: $on, at: $at}]' <<<"$S")"
  fi
  jq -cn --argjson state "$state" --arg a "BASE $top" '{state: $state, answer: $a}'
}

# stack_left_why <ref> <issue json>: why a ship-stack Run leaves the issue
# out, or nothing: a Stack holds one repo, and an issue with an open PR has
# its work in a PR this Run did not make.
stack_left_why() {
  if [ "${1%#*}" != "$slug" ]; then echo "in another repo; a Stack holds one repo"; return; fi
  jq -r '[(. // {}).closedByPullRequestsReferences.nodes[]? | select(.state == "OPEN") | .url] | first
    | if . then "has an open PR \(.)" else empty end' <<<"$2"
}

# stack_prs: each Layer's PR, the newest of its head branch, as
# {<ref>: <pr or null>}. A PR whose base is another Layer closes no issue on
# GitHub, so an issue's closing PRs miss it.
stack_prs() {
  local ref branch all="{}"
  while IFS=$'\t' read -r ref branch; do
    gh_out pr list --repo "$slug" --head "$branch" --state all --limit 1 --json number,url,state,baseRefName,headRefOid,mergeable,body \
      || die "gh could not list the PRs of $branch: $err"
    all="$(jq -c --arg r "$ref" --argjson p "$out" '.[$r] = ($p | first)' <<<"$all")"
  done < <(jq -r '.stack.layers[] | [.ref, .branch] | @tsv' <<<"$S")
  printf '%s\n' "$all"
}

# stack_facts <ref> <issue json> <issues> <layer prs>: what the script can
# check of a new issue, for the orchestrator's judgment: its label and title;
# sub_of, the set issue it is a sub-issue of, or null; lines, the path:N
# pairs its body names; and in_diff and layer_pr, by stack_blame, when it
# names lines and the Stack has Layers. <issues> is the set's issues by ref,
# and <layer prs> each Layer's PR, as stack_prs prints them.
stack_facts() {
  local lines blame='{"in_diff":null,"layer_pr":null}'
  lines="$(jq -c '[.body // "" | scan("[A-Za-z0-9_./-]+\\.[A-Za-z0-9]+:[0-9]+")]
    | reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end)' <<<"$2")"
  if [ "$lines" != "[]" ] && [ "$(jq '.stack.layers | length' <<<"$S")" -gt 0 ]; then blame="$(stack_blame "$lines" "$4")"; fi
  jq -c --arg r "$1" --arg label "$(label_of "$1")" --argjson S "$S" --argjson is "$3" --argjson lines "$lines" --argjson b "$blame" \
    '{label: $label, title, lines: $lines,
      sub_of: ([$S.set[] as $s | select(($is[$s].subIssues.nodes // []) | any("\(.repository.nameWithOwner)#\(.number)" == $r)) | $s] | first)}
     + $b' <<<"$2"
}

# stack_blame <lines json> <layer prs>: {in_diff, layer_pr} for the lines an
# issue names.
# A line is inside the Stack's diff when git blame on the Top gives a commit
# the default branch lacks; the lowest Layer whose branch holds that commit
# made it, and layer_pr is its PR. in_diff is true when one line is inside,
# false when none is, and null when a fetch or a blame fails.
stack_blame() {
  local path def top b l commit ref pr="" inside=false
  path="$(jq -r .path <<<"$S")"
  def="$(stack_default)"
  top="$(jq -r '.stack.layers | last | .branch' <<<"$S")"
  # shellcheck disable=SC2046 # one word per branch
  if ! stack_fetch "$path" "$def" $(jq -r '.stack.layers[].branch' <<<"$S"); then
    echo '{"in_diff":null,"layer_pr":null}'; return
  fi
  while IFS= read -r l; do
    commit="$(git -C "$path" blame -L "${l##*:},${l##*:}" --porcelain "origin/$top" -- "${l%:*}" 2>/dev/null | awk 'NR == 1 {print $1}')" || commit=""
    [ -n "$commit" ] || { echo '{"in_diff":null,"layer_pr":null}'; return; }
    ! git -C "$path" merge-base --is-ancestor "$commit" "origin/$def" || continue
    inside=true
    [ -z "$pr" ] || continue
    while IFS=$'\t' read -r ref b; do
      git -C "$path" merge-base --is-ancestor "$commit" "origin/$b" || continue
      pr="$(jq -r --arg r "$ref" '.[$r].url // empty' <<<"$2")"; break
    done < <(jq -r '.stack.layers[] | [.ref, .branch] | @tsv' <<<"$S")
  done < <(jq -r '.[]' <<<"$1")
  jq -cn --argjson in "$inside" --arg pr "$pr" '{in_diff: $in, layer_pr: (if $pr == "" then null else $pr end)}'
}

# stack_judge <refs json> <issues> <layer prs>: the new issues of a
# ship-stack Run, which join nothing by themselves. One the Run leaves out
# goes to .removed with its reason; the rest wait in .stack.judging with their
# facts for the orchestrator's `judged`. Prints {state, left}: the new S, and
# the issues this call left out, each {ref, label, why}.
stack_judge() {
  local got r j why state="$S" leaves="[]"
  [ "$1" != "[]" ] || { jq -cn --argjson state "$S" '{state: $state, left: []}'; return 0; }
  # shellcheck disable=SC2046 # one word per ref
  got="$(read_issues $(jq -r '.[]' <<<"$1"))" || die "$(tail -1 "$errf")"
  while IFS= read -r r; do
    j="$(jq -c --arg r "$r" '.[$r]' <<<"$got")"
    why="$(stack_left_why "$r" "$j")"
    if [ -n "$why" ]; then
      state="$(jq -c --arg r "$r" --arg w "$why" '.removed += [$r] | .stack.why[$r] = $w' <<<"$state")"
      leaves="$(jq -c --arg r "$r" --arg l "$(label_of "$r")" --arg w "$why" '. + [{ref: $r, label: $l, why: $w}]' <<<"$leaves")"
    elif [ "$j" != null ] && ! jq -e .error <<<"$j" >/dev/null; then
      state="$(jq -c --arg r "$r" --argjson f "$(stack_facts "$r" "$j" "$2" "$3")" '.stack.judging[$r] = $f' <<<"$state")"
    fi
  done < <(jq -r '.[]' <<<"$1")
  jq -cn --argjson state "$state" --argjson left "$leaves" '{state: $state, left: $left}'
}

# stack_link <layer prs>: GitHub's stack of the Layers' open PRs, bottom
# first, made once two are open and grown by each new one, per
# https://docs.github.com/en/rest/pulls/stacks. The Run goes on without it: a
# failure keeps gh's line in .stack.link.why, and is tried again only once
# more PRs are open. Takes each Layer's PR, as stack_prs prints them; prints
# {state}, the new S.
stack_link() {
  local open count number new n state="$S" flags=()
  open="$(jq -c --argjson lp "$1" '[.stack.layers[] | $lp[.ref] | select(. != null and .state == "OPEN") | .number]' <<<"$S")"
  count="$(jq length <<<"$open")"
  new="$(jq -c --argjson o "$open" '$o - (.stack.link.prs // [])' <<<"$S")"
  if [ "$count" -ge 2 ] && [ "$new" != "[]" ] \
     && [ "$(jq --argjson c "$count" '.stack.link.why != null and (.stack.link.tried // 0) >= $c' <<<"$S")" = false ]; then
    number="$(jq -r '.stack.link.number // empty' <<<"$S")"
    [ -n "$number" ] || new="$open"
    for n in $(jq -r '.[]' <<<"$new"); do flags+=(-F "pull_requests[]=$n"); done
    if gh_out api "repos/$slug/stacks${number:+/$number/add}" --method POST -H 'X-GitHub-Api-Version: 2026-03-10' "${flags[@]}"; then
      [ -n "$number" ] || number="$(jq -r .number <<<"$out")"
      state="$(jq -c --argjson n "$number" --argjson o "$open" '.stack.link = {number: $n, prs: $o}' <<<"$S")"
    else
      state="$(jq -c --arg w "$err" --argjson c "$count" '.stack.link.why = $w | .stack.link.tried = $c' <<<"$S")"
    fi
  fi
  jq -cn --argjson state "$state" '{state: $state}'
}

# stack_comment <layer prs>: one comment, `Repairs <pr>`, on the open PR of
# each Layer that repairs another, since make-pr writes the PR body anew on
# each update. A failed comment is tried again on the next check. Takes each
# Layer's PR, as stack_prs prints them; prints {state}, the new S.
stack_comment() {
  local url rep state="$S"
  while IFS=$'\t' read -r url rep; do
    gh_out pr comment "$url" --body "Repairs $rep" || continue
    state="$(jq -c --arg u "$url" '.stack.commented += [$u]' <<<"$state")"
  done < <(jq -r --argjson lp "$1" '.stack as $st | $st.layers[] | .ref as $r | ($st.repairs[$r] // empty) as $rep
    | $lp[$r] | select(. != null and .state == "OPEN" and (.url as $u | $st.commented | index([$u]) | not)) | [.url, $rep] | @tsv' <<<"$S")
  jq -cn --argjson state "$state" '{state: $state}'
}

# stack_ready <n>: the first word of ready-pr's verdict on PR <n>: READY,
# WAITING, or BLOCKED. ready.sh is the one rule for a ready PR.
stack_ready() {
  bash "$here/../../skills/ready-pr/scripts/ready.sh" "$slug" "$1" 2>/dev/null | awk 'NR == 1 {print $1}' || true
}

# stack_built <stages> <statuses> <layer prs>: true when every Layer's own
# loop is done: each open issue of the set that is no epic has its Place,
# each Layer has an open PR, no Layer's thread is starting or running, and no
# issue waits for a judgment. Takes each issue's stage, the threads' T3
# statuses, and each Layer's PR.
stack_built() {
  jq -e --argjson st "$1" --argjson ts "$2" --argjson lp "$3" '. as $S
    | [.stack.layers[].ref] as $L
    | all(.set[]; . as $r | $st[$r] == "epic" or $st[$r] == "done" or ($L | index([$r])) != null)
    and all(.stack.layers[]; $lp[.ref].state == "OPEN")
    and ((.stack.judging // {}) == {})
    and all(.stack.layers[]; .ref as $r | ([$S.threads[] | select(.ref == $r)] | last) as $rec
      | $rec.status != "pending" and (if $rec.thread then ($ts[$rec.thread].status // "") != "running" else true end))' <<<"$S" >/dev/null
}

# stack_onto <index>: the branch Layer <index> sits on: the default branch
# for the bottom, else the Layer below.
stack_onto() {
  if [ "$1" -eq 0 ]; then stack_default
  else jq -r --argjson i "$1" '.stack.layers[$i - 1].branch' <<<"$S"; fi
}

# stack_on: keeps each Layer's `.on`, the tip a Catch-up move replays from,
# at the newest tip of the branch below that the Layer holds. A Layer's own
# thread can rebase it onto the branch below, and a move from an older tip
# would replay the lower Layer's commits too. Prints {state}, the new S.
stack_on() {
  local n i branch onto tip path state="$S" branches=()
  n="$(jq '.stack.layers | length' <<<"$S")"
  [ "$n" -gt 0 ] || { jq -cn --argjson state "$S" '{state: $state}'; return 0; }
  path="$(jq -r .path <<<"$S")"
  while IFS= read -r branch; do branches+=("$branch"); done < <(jq -r '.stack.layers[].branch' <<<"$S")
  stack_fetch "$path" "$(stack_default)" "${branches[@]}" || die "could not fetch the Layers: $(tail -1 "$errf")"
  for ((i = 0; i < n; i++)); do
    branch="${branches[i]}"
    onto="$(stack_onto "$i")"
    tip="$(git -C "$path" rev-parse "origin/$onto")"
    git -C "$path" merge-base --is-ancestor "$tip" "origin/$branch" || continue
    state="$(jq -c --argjson i "$i" --arg t "$tip" '.stack.layers[$i].on = $t' <<<"$state")"
  done
  jq -cn --argjson state "$state" '{state: $state}'
}

# stack_pass <stages> <statuses> <layer prs> <sent>: the Catch-up pass, once
# every Layer's own loop is done and each Layer's PR is ready: bottom up,
# from .stack.pass.at, a Layer behind the branch it sits on is due to catch
# up, unless it clashed at this head; one that clashed, or whose last run is not green,
# gets `/ready-pr <url> --leave-above` in its thread; a ready one moves the
# pass on. Being behind is read first, since ready.sh counts a PR behind its
# base as ready. The base branch can move, and a passed Layer's run or
# review can turn, while the pass is above it, so a pass that reached the
# top looks once more from the bottom and goes back to the lowest Layer that
# is behind or not ready. A Run with no Layer passes at once. Takes what
# stack_built takes and the conflict sends this check claimed; prints {state,
# catch_up, sends, sent}: the new S, the Layer due or null, and the sends it
# adds. A send ends the pass, so one call sends at most once.
stack_pass() {
  local n at i ref branch onto pr head path state="$S" due=null one='{"sends":[],"sent":[]}'
  n="$(jq '.stack.layers | length' <<<"$S")"
  if [ "$(jq '.stack.pass == null' <<<"$S")" = true ]; then
    stack_built "$1" "$2" "$3" || { jq -cn --argjson state "$S" '{state: $state, catch_up: null, sends: [], sent: []}'; return 0; }
    while IFS= read -r pr; do
      [ "$(stack_ready "$pr")" = READY ] || { jq -cn --argjson state "$S" '{state: $state, catch_up: null, sends: [], sent: []}'; return 0; }
    done < <(jq -r --argjson lp "$3" '.stack.layers[] | $lp[.ref].number' <<<"$S")
    state="$(jq -c '.stack.pass = {at: 0, moved: {}, clash: {}}' <<<"$state")"
  fi
  path="$(jq -r .path <<<"$S")"
  at="$(jq '.stack.pass.at' <<<"$state")"
  while :; do
    while [ "$at" -lt "$n" ]; do
      IFS=$'\t' read -r ref branch < <(jq -r --argjson i "$at" '.stack.layers[$i] | [.ref, .branch] | @tsv' <<<"$S")
      onto="$(stack_onto "$at")"
      pr="$(jq -c --arg r "$ref" '.[$r]' <<<"$3")"
      [ "$(jq -r '.state // ""' <<<"$pr")" = OPEN ] || break
      stack_fetch "$path" "$onto" "$branch" || die "could not fetch $branch: $(tail -1 "$errf")"
      head="$(git -C "$path" rev-parse "origin/$branch")"
      if ! git -C "$path" merge-base --is-ancestor "origin/$onto" "origin/$branch"; then
        if [ "$(jq -r --arg r "$ref" '.stack.pass.clash[$r] // ""' <<<"$state")" = "$head" ]; then
          one="$(set -euo pipefail; stack_send "$ref" "$pr" "$head" "$4")"
        else
          due="$(jq -cn --arg r "$ref" --arg l "$(label_of "$ref")" --argjson p "$pr" --arg b "$branch" --arg o "$onto" \
            '{ref: $r, label: $l, pr: $p.url, branch: $b, onto: $o}')"
        fi
        break
      fi
      case "$(stack_ready "$(jq -r .number <<<"$pr")")" in
        READY) at=$((at + 1)) ;;
        BLOCKED) one="$(set -euo pipefail; stack_send "$ref" "$pr" "$head" "$4")"; break ;;
        *) break ;;
      esac
    done
    [ "$at" -eq "$n" ] || break
    for ((i = 0; i < n; i++)); do
      IFS=$'\t' read -r ref branch < <(jq -r --argjson i "$i" '.stack.layers[$i] | [.ref, .branch] | @tsv' <<<"$S")
      onto="$(stack_onto "$i")"
      stack_fetch "$path" "$onto" "$branch" || die "could not fetch $branch: $(tail -1 "$errf")"
      git -C "$path" merge-base --is-ancestor "origin/$onto" "origin/$branch" || { at="$i"; break; }
      [ "$(stack_ready "$(jq -r --arg r "$ref" '.[$r].number' <<<"$3")")" = READY ] || { at="$i"; break; }
    done
    [ "$at" -lt "$n" ] || break
  done
  state="$(jq -c --argjson at "$at" '.stack.pass.at = $at' <<<"$state")"
  jq -cn --argjson state "$state" --argjson due "$due" --argjson one "$one" '$one + {state: $state, catch_up: $due}'
}

# stack_send <ref> <pr json> <head> <sent>: `/ready-pr <url> --leave-above`
# for the Layer's thread, claimed once per head as a conflict send is, so a
# failed send shows on its card and is not sent again. <sent> is the sends
# this check already claimed. Prints {sends, sent}, each with the one entry
# it adds, or empty.
stack_send() {
  local rec send claim
  rec="$(jq -c --arg r "$1" '[.threads[] | select(.ref == $r)] | last' <<<"$S")"
  [ "$(jq -r '.thread // ""' <<<"$rec")" != "" ] || { echo '{"sends":[],"sent":[]}'; return 0; }
  if jq -e --argjson p "$2" --arg h "$3" --argjson sent "$4" '((.conflicts // []) + $sent) | any(.pr == $p.number and .head == $h)' <<<"$S" >/dev/null; then
    echo '{"sends":[],"sent":[]}'; return 0
  fi
  send="$(jq -cn --argjson rec "$rec" --argjson p "$2" --arg h "$3" --arg l "$(label_of "$1")" \
    '{ref: $rec.ref, label: $l, pr: $p.number, url: $p.url, head: $h, thread: $rec.thread, link: $rec.link,
      message: "/ready-pr \($p.url) --leave-above"}')"
  claim="$(jq -cn --argjson rec "$rec" --argjson p "$2" --arg h "$3" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{ref: $rec.ref, pr: $p.number, head: $h, thread: $rec.thread, at: $at}')"
  jq -cn --argjson send "$send" --argjson claim "$claim" '{sends: [$send], sent: [$claim]}'
}

# stack_catch_up <layer prs>: the move of the Layer the pass holds at, when
# it is behind the branch it sits on and did not clash at this head, by
# core/git/move-branch.sh, from the tip that branch had when the Layer last
# sat on it. Records the new head and the base tip the move used, both from
# the script's MOVED line, or the clash; a MOVED line is printed with
# seven-character tips, as ship-stack posts it. Prints {state, line, code}:
# the new S, the script's line, and its exit code, 1 when it did not move.
stack_catch_up() {
  local at ref branch on onto path head line url tips new base rc=0 state="$S"
  [ "$(jq '.stack.pass != null' <<<"$S")" = true ] || die "no Layer is due to catch up"
  at="$(jq '.stack.pass.at' <<<"$S")"
  [ "$at" -lt "$(jq '.stack.layers | length' <<<"$S")" ] || die "no Layer is due to catch up"
  IFS=$'\t' read -r ref branch on < <(jq -r --argjson i "$at" '.stack.layers[$i] | [.ref, .branch, .on] | @tsv' <<<"$S")
  onto="$(stack_onto "$at")"
  path="$(jq -r .path <<<"$S")"
  stack_fetch "$path" "$onto" "$branch" || die "could not fetch $branch: $(tail -1 "$errf")"
  head="$(git -C "$path" rev-parse "origin/$branch")"
  ! git -C "$path" merge-base --is-ancestor "origin/$onto" "origin/$branch" || die "no Layer is due to catch up"
  [ "$(jq -r --arg r "$ref" '.stack.pass.clash[$r] // ""' <<<"$S")" != "$head" ] || die "no Layer is due to catch up"
  line="$(bash "$core/git/move-branch.sh" "$path" "$branch" "$onto" "$on" "$(jq -r --arg r "$ref" '.[$r].url' <<<"$1")")" || rc=$?
  case "$line" in
    MOVED*)
      read -r _ url tips _ base <<<"$line"
      new="${tips#*..}"
      state="$(jq -c --arg r "$ref" --argjson i "$at" --arg new "$new" --arg on "$base" \
        '.stack.pass.moved[$r] = $new | .stack.layers[$i].on = $on' <<<"$S")"
      line="MOVED $url ${tips:0:7}..${new:0:7}" ;;
    CLASH*) state="$(jq -c --arg r "$ref" --arg h "$head" '.stack.pass.clash[$r] = $h' <<<"$S")" ;;
  esac
  jq -cn --argjson state "$state" --arg line "$line" --argjson code "$rc" '{state: $state, line: $line, code: $code}'
}

# stack_board <rows> <gone rows> <layer prs> <statuses> <sends>: the board's
# Stack part: the Layers bottom first, each with its state; the issues
# another Run holds; the issues left out, and the ones that wait for the
# user's answer, with the reason; and the GitHub link, or why there is none.
# Takes the board's rows, the removed issues' rows, each Layer's PR, the
# threads' T3 statuses, and this check's sends.
stack_board() {
  jq -c --argjson rows "$1" --argjson gone "$2" --argjson lp "$3" --argjson ts "$4" --argjson sends "$5" \
    --arg h "$slug" "$label_jq"'. as $S | (($rows + $gone) | map({key: .ref, value: .}) | from_entries) as $by
    | def url: "https://github.com/\(split("#")[0])/issues/\(split("#")[1])";
    {layers: [.stack.layers | to_entries[] | .key as $i | .value.ref as $r | $lp[$r] as $p
       | ([$S.threads[] | select(.ref == $r)] | last) as $rec
       | {label: ($r | ref_label($h)), title: $by[$r].title, url: ($r | url),
          pr: (if $p then {number: $p.number, url: $p.url} else null end), repairs: ($S.stack.repairs[$r] // null),
          state: (if $p == null then "no PR yet"
            elif $rec.thread and ($ts[$rec.thread].status // "") == "running" then "building"
            elif any($sends[]; .ref == $r) then "waits for its thread"
            elif $S.stack.pass and $S.stack.pass.at > $i then "ready"
            elif $S.stack.pass and $S.stack.pass.at == $i then "catching up"
            else "in review" end)}],
     held: [$rows[] | select((.wait // "") | startswith("owned by ")) | {label, title, url, owner: (.wait | ltrimstr("owned by "))}],
     left_out: ([.removed[] as $r | select($S.stack.why[$r]) | {label: ($r | ref_label($h)), title: $by[$r].title, url: ($r | url), why: $S.stack.why[$r]}]
       + [(.stack.judging // {}) | to_entries[] | select(.value.asked) | {label: .value.label, title: .value.title, url: (.key | url),
          why: "waits for you: \(.value.asked)"}]),
     link: (.stack.link | if .number then {number} elif .why then {why} else null end)}' <<<"$S"
}
