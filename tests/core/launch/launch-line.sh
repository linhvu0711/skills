# launch-line.sh: the cases for the core's launch/line.sh, which gives
# a thread's folder and first message. tests/run.sh sources this file after
# lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

LL="$here/../../core/launch/line.sh"

# ll_setup [repo]: a fresh temp folder T with the test repo at $T/repo, and
# the fake gh, whose `repo view` names main as the default branch and
# <repo>, acme/app unless given, as the repo gh sees in the checkout.
ll_setup() {
  repo
  fake_gh
  jq -cn --arg r "${1:-acme/app}" '{defaultBranchRef: {name: "main"}, nameWithOwner: $r}' > "$FAKE_GH/repo-view.json"
}

# ll_clone: make the test repo a checkout of acme/app on GitHub.
ll_clone() { git -C "$R" remote add origin https://github.com/acme/app.git; }

# ll_run <args...>: line.sh from T, with T as the search root and the repo
# map inside T.
ll_run() {
  cd "$T"
  run env KICKOFF_DEV_ROOT="$T" KICKOFF_REPO_MAP="$T/map.tsv" bash "$LL" "$@"
}

t_ll_ship_mode() {
  # Given: a checkout of acme/app; gh names acme/app
  ll_setup; ll_clone
  # When
  ll_run https://github.com/acme/app/issues/42 ship --mode merge
  # Then
  eq exit 0 "$code"
  eq stdout "{\"path\":\"$T/repo\",\"worktree\":null,\"command\":\"ship\",\"mode\":\"merge\",\"slash_command\":\"/ship --merge\",\"message\":\"\$ship --merge --here #42\"}" "$out"
}

t_ll_ready_pr() {
  # Given: a checkout of acme/app; PR 80 is on feat/42-a, which a worktree holds
  ll_setup; ll_clone
  printf '{"headRefName":"feat/42-a","isCrossRepository":false}\n' > "$FAKE_GH/pr-view.json"
  git -C "$R" worktree add -q -b feat/42-a "$T/w one"
  # When
  ll_run https://github.com/acme/app/issues/42 ready-pr --pr https://github.com/acme/app/pull/80
  # Then
  eq exit 0 "$code"
  eq "message and worktree" "\$ready-pr --here #80|$T/w one" "$(jq -r '"\(.message)|\(.worktree)"' <<<"$out")"
}

t_ll_complete_task() {
  # Given: a checkout of acme/app; gh names acme/app
  ll_setup; ll_clone
  # When
  ll_run https://github.com/acme/app/issues/42 complete-task
  # Then
  has stdout '"mode":"","slash_command":"/complete-task","message":"$complete-task --here #42"' "$out"
}

t_ll_complete_task_ready() {
  # Given: a checkout of acme/app; gh names acme/app
  ll_setup; ll_clone
  # When
  ll_run https://github.com/acme/app/issues/42 complete-task --mode ready
  # Then
  eq exit 0 "$code"
  has stdout '"mode":"ready","slash_command":"/complete-task --ready","message":"$complete-task --ready --here #42"' "$out"
}

t_ll_ship_run() {
  # Given: a checkout of acme/app; gh names acme/app
  ll_setup; ll_clone
  # When
  ll_run https://github.com/acme/app/issues/70 ship '#12' '#14'
  # Then
  eq exit 0 "$code"
  eq stdout "{\"path\":\"$T/repo\",\"worktree\":null,\"command\":\"ship\",\"mode\":\"\",\"slash_command\":\"/ship\",\"message\":\"\$ship --here #70 #12 #14\"}" "$out"
}

t_ll_ship_on() {
  # Given: a checkout of acme/app; gh names acme/app
  ll_setup; ll_clone
  # When
  ll_run https://github.com/acme/app/issues/42 ship on https://github.com/acme/app/pull/80
  # Then
  eq exit 0 "$code"
  eq stdout "{\"path\":\"$T/repo\",\"worktree\":null,\"command\":\"ship\",\"mode\":\"\",\"slash_command\":\"/ship\",\"message\":\"\$ship --here #42 on #80\"}" "$out"
}

t_ll_ship_on_branch() {
  # Given: a checkout of acme/app; gh names acme/app
  ll_setup; ll_clone
  # When
  ll_run https://github.com/acme/app/issues/42 ship on feat/teams
  # Then
  eq exit 0 "$code"
  eq stdout "$(jq -cn --arg path "$T/repo" '{path: $path, worktree: null, command: "ship", mode: "", slash_command: "/ship", message: "$ship --here #42 on feat/teams"}')" "$out"
}

t_ll_ship_place() {
  # Given: a checkout of acme/app; gh names acme/app
  ll_setup; ll_clone
  # When
  ll_run https://github.com/acme/app/issues/43 ship on feat/42-a --mode ready --place 'bash /x/orchestrate.sh place acme/app --thread f1 acme/app#43'
  # Then
  eq exit 0 "$code"
  eq message "\$ship --ready --here #43 on feat/42-a --place 'bash /x/orchestrate.sh place acme/app --thread f1 acme/app#43'" "$(jq -r .message <<<"$out")"
}

cases=(
  "ship takes the run's tickets|t_ll_ship_run"
  "ship on a stack names the PR|t_ll_ship_on"
  "ship on a branch names the branch|t_ll_ship_on_branch"
  "ship line carries the place command|t_ll_ship_place"
  "ship with a mode names the issue by number|t_ll_ship_mode"
  "ready-pr names the PR and the worktree on its branch|t_ll_ready_pr"
  "complete-task starts at once|t_ll_complete_task"
  "complete-task in ready mode waits for go|t_ll_complete_task_ready"
)
