# stack.sh: the Stack's git work and GitHub calls for a ship-stack Run of
# orchestrate.sh. orchestrate.sh sources it; it defines functions and runs
# nothing. Each function reads and writes the run's state in S and stops
# with die, as orchestrate.sh's own functions do.
# No EXIT trap, since this file is sourced, see docs/adr/0051-a-sourced-helper-sets-no-trap.md

# stack_default: the repo's default branch, from GitHub.
stack_default() {
  gh_out repo view "$slug" --json defaultBranchRef -q .defaultBranchRef.name || die "gh could not name the default branch: $err"
  printf '%s\n' "$out"
}

# stack_place <ref> <worktree> <branch>: the Place step, run under the run's
# lock. The Top is the last Layer's branch, or the default branch while the
# Stack is empty; a ref that has its Place already keeps its own base. A
# branch that sits on the Top is pushed, becomes the new Layer, and the
# answer is `BASE <top>`; else the answer is `MOVE <top>`, and nothing is
# pushed or written.
stack_place() {
  local ref="$1" wt="$2" branch="$3" top placed on
  placed="$(jq -r --arg r "$ref" '[.stack.layers[] | select(.ref == $r)] | first | .base // empty' <<<"$S")"
  top="${placed:-$(jq -r '.stack.layers | last | .branch // empty' <<<"$S")}"
  [ -n "$top" ] || top="$(stack_default)"
  GIT_TERMINAL_PROMPT=0 git -C "$wt" fetch -q origin "+refs/heads/$top:refs/remotes/origin/$top" 2>"$errf" \
    || die "could not fetch $top: $(tail -1 "$errf")"
  if ! git -C "$wt" merge-base --is-ancestor "origin/$top" HEAD; then
    echo "MOVE $top"; return
  fi
  GIT_TERMINAL_PROMPT=0 git -C "$wt" push -q --force-with-lease -u origin "$branch" 2>"$errf" \
    || die "could not push $branch: $(tail -1 "$errf")"
  if [ -z "$placed" ]; then
    on="$(git -C "$wt" rev-parse "origin/$top")"
    S="$(jq -c --arg r "$ref" --arg b "$branch" --arg t "$top" --arg on "$on" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
      '.stack.layers += [{ref: $r, branch: $b, base: $t, on: $on, at: $at}]' <<<"$S")"
    save
  fi
  echo "BASE $top"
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

# stack_facts <ref> <issue json>: what the script can check of a new issue,
# for the orchestrator's judgment: its label and title; sub_of, the set
# issue it is a sub-issue of, or null; lines, the path:N pairs its body
# names; and in_diff and layer_pr, by stack_blame, when it names lines and
# the Stack has Layers. It reads the set's issues in `issues` and the Layers'
# PRs in `layer_prs`, both observe's.
stack_facts() {
  local lines blame='{"in_diff":null,"layer_pr":null}'
  lines="$(jq -c '[.body // "" | scan("[A-Za-z0-9_./-]+\\.[A-Za-z0-9]+:[0-9]+")]
    | reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end)' <<<"$2")"
  if [ "$lines" != "[]" ] && [ "$(jq '.stack.layers | length' <<<"$S")" -gt 0 ]; then blame="$(stack_blame "$lines")"; fi
  jq -c --arg r "$1" --arg label "$(label_of "$1")" --argjson S "$S" --argjson is "$issues" --argjson lines "$lines" --argjson b "$blame" \
    '{label: $label, title, lines: $lines,
      sub_of: ([$S.set[] as $s | select(($is[$s].subIssues.nodes // []) | any("\(.repository.nameWithOwner)#\(.number)" == $r)) | $s] | first)}
     + $b' <<<"$2"
}

# stack_blame <lines json>: {in_diff, layer_pr} for the lines an issue names.
# A line is inside the Stack's diff when git blame on the Top gives a commit
# the default branch lacks; the lowest Layer whose branch holds that commit
# made it, and layer_pr is its PR. in_diff is true when one line is inside,
# false when none is, and null when a fetch or a blame fails.
stack_blame() {
  local path def top b l commit ref pr="" inside=false specs=()
  path="$(jq -r .path <<<"$S")"
  def="$(stack_default)"
  top="$(jq -r '.stack.layers | last | .branch' <<<"$S")"
  for b in "$def" $(jq -r '.stack.layers[].branch' <<<"$S"); do specs+=("+refs/heads/$b:refs/remotes/origin/$b"); done
  if ! GIT_TERMINAL_PROMPT=0 git -C "$path" fetch -q --no-write-fetch-head origin "${specs[@]}" 2>/dev/null; then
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
      pr="$(jq -r --arg r "$ref" '.[$r].url // empty' <<<"$layer_prs")"; break
    done < <(jq -r '.stack.layers[] | [.ref, .branch] | @tsv' <<<"$S")
  done < <(jq -r '.[]' <<<"$1")
  jq -cn --argjson in "$inside" --arg pr "$pr" '{in_diff: $in, layer_pr: (if $pr == "" then null else $pr end)}'
}

# stack_judge <refs json>: the new issues of a ship-stack Run, which join
# nothing by themselves. One the Run leaves out goes to .removed with its
# reason, and into `left`; the rest wait in .stack.judging with their facts
# for the orchestrator's `judged`. It writes S and observe's `left`.
stack_judge() {
  local got r j why
  [ "$1" != "[]" ] || return 0
  # shellcheck disable=SC2046 # one word per ref
  got="$(read_issues $(jq -r '.[]' <<<"$1"))" || die "$(tail -1 "$errf")"
  while IFS= read -r r; do
    j="$(jq -c --arg r "$r" '.[$r]' <<<"$got")"
    why="$(stack_left_why "$r" "$j")"
    if [ -n "$why" ]; then
      S="$(jq -c --arg r "$r" --arg w "$why" '.removed += [$r] | .stack.why[$r] = $w' <<<"$S")"
      left="$(jq -c --arg r "$r" --arg l "$(label_of "$r")" --arg w "$why" '. + [{ref: $r, label: $l, why: $w}]' <<<"$left")"
    elif [ "$j" != null ] && ! jq -e .error <<<"$j" >/dev/null; then
      S="$(jq -c --arg r "$r" --argjson f "$(stack_facts "$r" "$j")" '.stack.judging[$r] = $f' <<<"$S")"
    fi
  done < <(jq -r '.[]' <<<"$1")
}
