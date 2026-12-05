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
