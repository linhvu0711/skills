# kickoff.sh: the cases for run-in-t3's kickoff.sh: route, thread, text, label, and rate,
# the T3 check, and the project add, seen through the fake gh and a fake t3.
# tests/run.sh sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

K="$here/../../../skills/run-in-t3/scripts/kickoff.sh"

# kt_setup <project>: a fresh temp folder T, the fake gh, one checkout of
# acme/app at $T/dev/app, and a fake t3 first on PATH. t3 logs each call as
# one line in $T/t3.log. <project> is `found` (the checkout is a T3 project)
# or `missing` (it is one once `project add` ran). GitHub holds the issues of
# kt_issues.
kt_setup() {
  T="$(cd "$(mktemp -d)" && pwd -P)"
  fake_gh
  printf '{"defaultBranchRef":{"name":"main"},"nameWithOwner":"acme/app"}\n' > "$FAKE_GH/repo-view.json"
  kt_issues > "$FAKE_GH/graphql.app.json"
  git init -q -b main "$T/dev/app"
  git -C "$T/dev/app" -c user.email=t@example.invalid -c user.name=t commit -q --allow-empty -m init
  git -C "$T/dev/app" remote add origin https://github.com/acme/app.git
  [ "$1" != found ] || touch "$T/t3.project"
  cat > "$T/bin/t3" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$FAKE_T3_DIR/t3.log"
case "$1 $2" in
  "thread list") [ -e "$FAKE_T3_DIR/t3.project" ] || { echo "No T3 Code project matches '$4'." >&2; exit 1; }; echo '[]' ;;
  "project add") touch "$FAKE_T3_DIR/t3.project" ;;
  *) printf 'fake t3: no route for %s\n' "$*" >&2; exit 2 ;;
esac
EOF
  chmod +x "$T/bin/t3"
  export FAKE_T3_DIR="$T"
}

# kt_issue <n> <title> <labels> [parent] [subs] [prs]: one issue as GitHub's
# GraphQL gives it, its labels in the Label store. <labels> is a comma list,
# [parent] a number, [subs] a comma list of open sub-issue numbers, [prs] a
# comma list of open PR URLs.
kt_issue() {
  fake_labels acme/app "$1" ${3//,/ }
  jq -cn --argjson n "$1" --arg t "$2" --arg p "${4:-}" --arg s "${5:-}" --arg r "${6:-}" '
    def list: if . == "" then [] else split(",") end;
    {number: $n, title: $t, state: "OPEN", url: "https://github.com/acme/app/issues/\($n)",
     parent: (if $p == "" then null else {number: ($p | tonumber), repository: {nameWithOwner: "acme/app"}} end),
     subIssues: {nodes: [$s | list | .[] | {number: tonumber, title: "", state: "OPEN", repository: {nameWithOwner: "acme/app"}}]},
     closedByPullRequestsReferences: {nodes: [$r | list | .[] | {url: ., state: "OPEN"}]}}'
}

# kt_issues: the repo's issues, keyed as kickoff.sh asks for them.
# #12 and #14 are tickets of epic #70; #42 a bug, #43 has open PR #80, #44
# is size S and easy, #18 size M and medium, #15 and #17 bugs, #16 has no label, and #71 a
# closed epic with open ticket #12. Epic #72 holds #44 and acme/lib#42;
# #46 and #47 are easy size S tickets of acme/lib#9. GitHub spells the repo of
# epic #73's ticket #44 Acme/App.
kt_issues() {
  jq -cn \
    --argjson i12 "$(kt_issue 12 "Add CSV" size/S,difficulty/easy 70)" \
    --argjson i14 "$(kt_issue 14 "Add JSON" size/M,difficulty/medium 70)" \
    --argjson i70 "$(kt_issue 70 "Order export" "" "" 12,14)" \
    --argjson i42 "$(kt_issue 42 "Login fails" bug)" \
    --argjson i43 "$(kt_issue 43 "Fix export" "" "" "" https://github.com/acme/app/pull/80)" \
    --argjson i44 "$(kt_issue 44 "Export orders" size/S,difficulty/easy)" \
    --argjson i18 "$(kt_issue 18 "Export XML" size/M,difficulty/medium)" \
    --argjson i15 "$(kt_issue 15 "Slow page" bug)" \
    --argjson i17 "$(kt_issue 17 "Bad link" bug)" \
    --argjson i16 "$(kt_issue 16 "Old idea" "")" \
    --argjson i71 "$(kt_issue 71 "Old export" "" "" 12 | jq -c '.state = "CLOSED"')" \
    --argjson i72 "$(kt_issue 72 "Shared login" "" "" 44 | jq -c '.subIssues.nodes += [{number: 42, title: "Lib login", state: "OPEN", repository: {nameWithOwner: "acme/lib"}}]')" \
    --argjson i46 "$(kt_issue 46 "Lib CSV" size/S,difficulty/easy 9 | jq -c '.parent.repository.nameWithOwner = "acme/lib"')" \
    --argjson i47 "$(kt_issue 47 "Lib JSON" size/S,difficulty/easy 9 | jq -c '.parent.repository.nameWithOwner = "acme/lib"')" \
    --argjson i73 "$(kt_issue 73 "Spelled export" "" "" 44 | jq -c '.subIssues.nodes[0].repository.nameWithOwner = "Acme/App"')" \
    '{data: {repository: {i73: $i73, i12: $i12, i14: $i14, i70: $i70, i42: $i42, i43: $i43, i44: $i44, i18: $i18, i15: $i15, i17: $i17, i16: $i16, i71: $i71, i72: $i72, i46: $i46, i47: $i47}}}'
}

# kt_go [off-path] <args...>: kickoff from T, inside T3 Code, with the search root
# and the repo map inside T, asked from Claude Code, on the test tier file or
# the one TIERS names.
# `off-path` moves the fake t3 out of PATH and drops every PATH folder that
# holds a t3, so only T3CODE_CLI_PATH names it and the real T3 app is never
# reached.
kt_go() {
  local t3="T3CODE_CLI_PATH=$T/bin/t3" path="$PATH" dir
  if [ "${1:-}" = off-path ]; then
    shift
    mkdir -p "$T/t3home"; mv "$T/bin/t3" "$T/t3home/t3"; t3="T3CODE_CLI_PATH=$T/t3home/t3"
    path=""
    while IFS= read -r dir; do
      [ -x "$dir/t3" ] || path="${path:+$path:}$dir"
    done < <(tr ':' '\n' <<<"$PATH")
  fi
  cd "$T"
  case "$1" in route|thread|text) set -- "$1" "$2" --harness claude "${@:3}" ;; esac
  run env -u T3CODE_CLI_PATH PATH="$path" MODEL_TIERS="${TIERS:-$tests_dir/fixtures/model-tiers.md}" "$t3" KICKOFF_DEV_ROOT="$T/dev" KICKOFF_REPO_MAP="$T/map.tsv" bash "$K" "$@"
}

# kt_thread <step> <model> <effort> <fallback-json> <reason> <message> <title> <project> [worktree]:
# the thread line for the checkout at $T/dev/app, its worktree null with none.
kt_thread() {
  jq -cn --arg step "$1" --arg model "$2" --arg effort "$3" --argjson fallback "$4" --arg reason "$5" --arg message "$6" \
    --arg title "$7" --arg project "$8" --arg path "$T/dev/app" --arg worktree "${9:-}" \
    '{step: $step, model: $model, model_from: "default", effort: $effort, effort_from: "default", reason: $reason,
      path: $path, worktree: (if $worktree == "" then null else $worktree end), slash_command: "/\($step)", message: $message, thread_title: $title, project: $project, fallback: $fallback}'
}

t_kt_route_steps() {
  # Given: #42 a bug, #43 with open PR #80, #44 size S
  kt_setup found
  # When
  kt_go route acme/app 42 43 44
  # Then
  eq exit 0 "$code"
  eq stdout '{"number":42,"title":"Login fails","parent":null,"stage":"bug","step":"triage","stop":false,"model":"claude-opus-5-5","model_from":"default","effort":"high","effort_from":"default","reason":"bug","pr":null}
{"number":43,"title":"Fix export","parent":null,"stage":"pr","step":"ready-pr","stop":false,"model":"claude-opus-5-5","model_from":"default","effort":"high","effort_from":"default","reason":"open PR https://github.com/acme/app/pull/80","pr":"https://github.com/acme/app/pull/80"}
{"number":44,"title":"Export orders","parent":null,"stage":"ticket","step":"ship","stop":false,"model":"gemini-4-neon","model_from":"default","effort":"medium","effort_from":"default","reason":"size S","pr":null,"fallback":{"model":"claude-opus-5-5","effort":"high"},"size":"S","tier":3}' "$out"
}

t_kt_bug_thread() {
  # Given: #42 a bug
  kt_setup found
  # When
  kt_go thread acme/app triage 42
  # Then
  eq exit 0 "$code"
  eq stdout "$(kt_thread triage claude-opus-5-5 high null bug "\$triage --here #42" "#42 Login fails" found)" "$out"
}

t_kt_pr_thread() {
  # Given: #43 with open PR #80 on feat/43-a, which a worktree holds
  kt_setup found
  printf '{"headRefName":"feat/43-a","isCrossRepository":false}\n' > "$FAKE_GH/pr-view.json"
  git -C "$T/dev/app" worktree add -q -b feat/43-a "$T/w"
  # When
  kt_go thread acme/app ready-pr 43
  # Then
  eq exit 0 "$code"
  eq stdout "$(kt_thread ready-pr claude-opus-5-5 high null "open PR https://github.com/acme/app/pull/80" "\$ready-pr --here #80" "#43 Fix export" found "$T/w")" "$out"
}

t_kt_ship_thread() {
  # Given: #44 size S
  kt_setup found
  # When
  kt_go thread acme/app ship 44
  # Then
  eq exit 0 "$code"
  eq stdout "$(kt_thread ship gemini-4-neon medium '{"model":"claude-opus-5-5","effort":"high"}' "size S" "\$ship --here #44" "#44 Export orders" found)" "$out"
}

t_kt_adds_project_once() {
  # Given: #44 size S, the checkout is not a T3 project yet
  kt_setup missing
  # When: the thread line is made twice
  kt_go thread acme/app ship 44; first="$out"
  kt_go thread acme/app ship 44
  # Then
  eq "project add calls" "project add $T/dev/app" "$(grep '^project add' "$T/t3.log")"
  eq "run 1" "$(kt_thread ship gemini-4-neon medium '{"model":"claude-opus-5-5","effort":"high"}' "size S" "\$ship --here #44" "#44 Export orders" added)" "$first"
  eq "run 2" "$(kt_thread ship gemini-4-neon medium '{"model":"claude-opus-5-5","effort":"high"}' "size S" "\$ship --here #44" "#44 Export orders" found)" "$out"
}

t_kt_t3_off_path() {
  # Given: #44 size S, not a T3 project yet, and no t3 on PATH; only
  # T3CODE_CLI_PATH names the t3 command
  kt_setup missing
  # When
  kt_go off-path thread acme/app ship 44
  # Then
  eq exit 0 "$code"
  eq stdout "$(kt_thread ship gemini-4-neon medium '{"model":"claude-opus-5-5","effort":"high"}' "size S" "\$ship --here #44" "#44 Export orders" added)" "$out"
}

t_kt_run_of_epic() {
  # Given: #12 and #14, both tickets of epic #70
  kt_setup found
  # When
  kt_go thread acme/app ship 12 14
  # Then
  eq exit 0 "$code"
  eq message "\$ship --here #70 #12 #14" "$(jq -r .message <<<"$out")"
}

t_kt_grouped_level() {
  # Given: #12 (size/S alone, so --difficulty counts for it) and #14 (size/M, difficulty/medium) of epic #70
  kt_setup found
  fake_labels acme/app 12 size/S
  # When
  kt_go thread acme/app --difficulty 12=hard ship 12 14
  # Then
  eq stdout "$(kt_thread ship gemini-4-neon high '{"model":"claude-fable-5-2","effort":"high"}' "size M of 2 tickets" "\$ship --here #70 #12 #14" "#12 #14 Add CSV" found)" "$out"
}

t_kt_grouped_total_l() {
  # Given: the switch off, so both tickets start at the effort high; #12 (size/M, difficulty/easy) and #14 (size/M, difficulty/hard) of epic #70
  kt_setup found
  fake_labels acme/app 12 size/M difficulty/easy; fake_labels acme/app 14 size/M difficulty/hard
  sed 's/^Small-ship switch: .*/Small-ship switch: off/' "$tests_dir/fixtures/model-tiers.md" > "$T/tiers.md"
  # When
  TIERS="$T/tiers.md" kt_go thread acme/app ship 12 14
  # Then
  eq stdout "$(kt_thread ship claude-fable-5-2 high null "size L of 2 tickets" "\$ship --here #70 #12 #14" "#12 #14 Add CSV" found)" "$out"
}

t_kt_whole_epic() {
  # Given: epic #70 with open tickets #12 (size S) and #14 (size M)
  kt_setup found
  # When
  kt_go thread acme/app ship 70
  # Then
  eq exit 0 "$code"
  eq line "\$ship --here #70|size M of 2 tickets|#70 Order export" "$(jq -r '[.message, .reason, .thread_title] | join("|")' <<<"$out")"
}

t_kt_route_epic() {
  # Given: epic #70 with open tickets #12 and #14
  kt_setup found
  # When
  kt_go route acme/app 70
  # Then
  eq exit 0 "$code"
  eq lines '70|epic||null
12|ticket|ship|70
14|ticket|ship|70' "$(jq -r '[.number, .stage, (.step // ""), .parent] | map(tostring) | join("|")' <<<"$out")"
}

t_kt_route_closed_epic() {
  # Given: closed epic #71 with open ticket #12
  kt_setup found
  # When
  kt_go route acme/app 71
  # Then
  eq exit 0 "$code"
  eq lines '71|done|' "$(jq -r '[.number, .stage, (.step // "")] | map(tostring) | join("|")' <<<"$out")"
}

t_kt_thread_closed_epic() {
  # Given: closed epic #71 with open ticket #12
  kt_setup found
  # When
  kt_go thread acme/app ship 71
  # Then
  eq exit 1 "$code"
  eq "last stderr line" "stop: #71 is closed" "$(printf '%s\n' "$err" | tail -1)"
  eq stdout "" "$out"
}

t_kt_route_other_repo_child() {
  # Given: epic #72 holds #44 (size S; its own data names no parent) and
  # acme/lib#42; acme/app#42 is a bug
  kt_setup found
  # When
  kt_go route acme/app 72
  # Then
  eq exit 0 "$code"
  eq lines '72|epic||null|has sub-issues: the caller routes its open ones
44|ticket|ship|null|size S
42|null||72|in acme/lib: start it from there' "$(jq -r '[.number, .stage, (.step // ""), .parent, .reason] | map(tostring) | join("|")' <<<"$out")"
}

t_kt_thread_other_repo_child() {
  # Given: epic #72 holds #44 (size S) and acme/lib#42
  kt_setup found
  # When
  kt_go thread acme/app ship 72
  # Then
  eq exit 1 "$code"
  eq "last stderr line" "stop: #72 has tickets in other repos: name its tickets in acme/app" "$(printf '%s\n' "$err" | tail -1)"
}

t_kt_repo_case() {
  # Given: epic #73 holds #44 (size S), in a repo GitHub spells Acme/App
  kt_setup found
  # When
  kt_go thread acme/app ship 73
  # Then
  eq exit 0 "$code"
  eq message "\$ship --here #73" "$(jq -r .message <<<"$out")"
}

t_kt_other_repo_parent() {
  # Given: #46 and #47, size S tickets of acme/lib#9
  kt_setup found
  # When
  kt_go thread acme/app ship 46 47
  # Then
  eq exit 0 "$code"
  eq message "\$ship --here #46 #47" "$(jq -r .message <<<"$out")"
}

t_kt_stack_on_open_pr() {
  # Given: #44 size S, and PR #80 open, in a repo GitHub spells Acme/App
  kt_setup found
  echo '{"state":"OPEN","url":"https://github.com/Acme/App/pull/80"}' > "$FAKE_GH/pr-view.json"
  # When
  kt_go thread acme/app --on 80 ship 44
  # Then
  eq exit 0 "$code"
  eq line "\$ship --here #44 on #80|#44 on #80 Export orders" "$(jq -r '[.message, .thread_title] | join("|")' <<<"$out")"
}

t_kt_stack_on_merged_pr() {
  # Given: #44 size S, and PR #80 merged
  kt_setup found
  echo '{"state":"MERGED","url":"https://github.com/acme/app/pull/80"}' > "$FAKE_GH/pr-view.json"
  # When
  kt_go thread acme/app --on 80 ship 44
  # Then
  eq exit 1 "$code"
  eq "last stderr line" "stop: PR #80 is merged, not open: nothing to stack on" "$(printf '%s\n' "$err" | tail -1)"
  eq stdout "" "$out"
}

t_kt_stack_pr_unreadable() {
  # Given: #44 size S, and GitHub cannot find PR #999
  kt_setup found
  echo "no pull requests found" > "$FAKE_GH/pr-view.fail"
  # When
  kt_go thread acme/app --on 999 ship 44
  # Then
  eq exit 2 "$code"
  eq "last stderr line" "stop: gh could not read PR #999 in acme/app: no pull requests found" "$(printf '%s\n' "$err" | tail -1)"
}

t_kt_on_pr_url() {
  # Given: #44 size S, and PR #80 open
  kt_setup found
  echo '{"state":"OPEN","url":"https://github.com/Acme/App/pull/80"}' > "$FAKE_GH/pr-view.json"
  # When
  kt_go thread acme/app --on https://github.com/acme/app/pull/80 ship 44
  # Then
  eq exit 0 "$code"
  eq line "\$ship --here #44 on #80|#44 on #80 Export orders" "$(jq -r '[.message, .thread_title] | join("|")' <<<"$out")"
}

t_kt_on_branch() {
  # Given: #44 size S, and no PR fixture: a branch needs no gh call
  kt_setup found
  # When
  kt_go thread acme/app --on feat/teams ship 44
  # Then
  eq exit 0 "$code"
  eq line "\$ship --here #44 on feat/teams|#44 on feat/teams Export orders" "$(jq -r '[.message, .thread_title] | join("|")' <<<"$out")"
}

t_kt_pick_thread() {
  # Given: #44 size S, and the user said "triage it"
  kt_setup found
  # When
  kt_go thread acme/app --pick 44=triage triage 44
  # Then
  eq exit 0 "$code"
  eq stdout "$(kt_thread triage claude-opus-5-5 high null "you picked /triage" "\$triage --here #44" "#44 Export orders" found)" "$out"
}

# kt_store <n>: issue <n>'s labels in the store, as show prints them.
kt_store() { python3 "$here/../../../core/github/label_store.py" show acme/app "$1"; }

t_kt_label_writes() {
  # Given: #16 "Old idea" with no label
  kt_setup found
  # When
  kt_go label acme/app 16 triage
  # Then
  eq "line and store" 'labeled #16 bug|{"16":["bug"]}' "$out|$(kt_store 16)"
}

t_kt_rate_writes() {
  # Given: #16 "Old idea" with no label; the comment succeeds
  kt_setup found
  : > "$FAKE_GH/issue-comment.json"
  # When
  kt_go rate acme/app 16 --unknowns low "one file" --stakes high "a saved file format"
  # Then
  eq "rating and store" '{"level":"medium","lines":["labeled #16 difficulty/medium"]}|{"16":["difficulty/medium"]}' \
    "$out|$(kt_store 16)"
}

t_kt_rate_no_model() {
  # Given: the call that writes #16's rating, with a flag that picks a model
  kt_setup found
  : > "$FAKE_GH/issue-comment.json"
  local flag
  for flag in --model --effort; do
    # When
    kt_go rate acme/app 16 "$flag" high --unknowns low "one file" --stakes high "a saved file format"
    # Then
    eq "$flag exit, stop, store" "64|stop: $flag needs a value, with route, thread, or text|{\"16\":[]}" \
      "$code|$(grep -m1 '^stop:' <<<"$err")|$(kt_store 16)"
  done
}

t_kt_label_size() {
  # Given: #16 "Old idea" with no label
  kt_setup found
  # When
  kt_go label acme/app 16 ship --size M
  # Then
  eq "line and store" 'labeled #16 size/M|{"16":["size/M"]}' "$out|$(kt_store 16)"
}

t_kt_bad_value() {
  # Given: #44 size S; the passing case is --difficulty 44=hard, here the
  # value is bogus
  kt_setup found
  # When
  kt_go thread acme/app --difficulty 44=bogus ship 44
  # Then: the Router's stop, shown once
  eq "exit, stop, stops" "64|stop: --difficulty must be easy, medium, or hard, got: bogus|1" \
    "$code|$(grep -m1 '^stop:' <<<"$err")|$(grep -c '^stop:' <<<"$err")"
}

t_kt_size_alone() {
  # Given: #44 size S; the passing case is --answer 44=ship --size 44=M, here
  # the answer is left out
  kt_setup found
  # When
  kt_go route acme/app --size 44=M 44
  # Then
  eq "exit and stop" "64|stop: --size goes only with a ship answer" "$code|$(grep -m1 '^stop:' <<<"$err")"
}

# kt_text <owner/repo>: kickoff text for a bug in plain words, whose
# three lines hold quotes, a `$`, and an issue number. Sets text to those lines.
kt_text() {
  text='The "Export" button does nothing.

- Proven: $HOME/x.ts:4 drops the click, see #42'
  printf '%s\n' "$text" > "$T/text.md"
  kt_go text "$1" --title "Export button does nothing" triage "$T/text.md"
}

t_kt_text_thread() {
  # Given: a problem in plain words, with no issue
  kt_setup found
  # When
  kt_text acme/app
  # Then
  eq exit 0 "$code"
  eq stdout "$(kt_thread triage claude-opus-5-5 high null "answer triage" "\$triage --here $text" "Export button does nothing" found)" "$out"
}

t_kt_text_ship_model() {
  # Given: a hard size S change in plain words
  kt_setup found
  echo "Add a CSV export." > "$T/text.md"
  # When: the line is made with the Router's model, then with a named one
  lines=""
  for named in "" "--model sonnet --effort low"; do
    # shellcheck disable=SC2086 # the row's flags are words
    kt_go text acme/app --title "CSV export" --size S --difficulty hard $named ship "$T/text.md"
    lines="$lines$(jq -r '[.message, .model, .effort, .fallback.effort // "none"] | join("|")' <<<"$out")
"
  done
  # Then
  eq lines "\$ship --here Add a CSV export.|gemini-4-neon|high|high
\$ship --here Add a CSV export.|sonnet|low|none
" "$lines"
}

t_kt_text_no_checkout() {
  # Given: the same problem, in a repo with no checkout here
  kt_setup found
  # When
  kt_text acme/lib
  # Then
  eq "exit and stdout" "3|" "$code|$out"
  eq "last stderr line" "stop: no checkout of acme/lib under $T/dev. Clone it, or add a line to $T/map.tsv: acme/lib<TAB>/path" "$(printf '%s\n' "$err" | tail -1)"
}

cases=(
  "route gives each issue its step|t_kt_route_steps"
  "a grouped thread takes the highest level|t_kt_grouped_level"
  "a grouped thread of total size L takes the hardest tier|t_kt_grouped_total_l"
  "a bug thread is triage at high|t_kt_bug_thread"
  "a PR thread names the PR|t_kt_pr_thread"
  "a size S thread is ship at medium|t_kt_ship_thread"
  "tickets of one epic go as a run|t_kt_run_of_epic"
  "a whole epic is one ship thread|t_kt_whole_epic"
  "route opens an epic|t_kt_route_epic"
  "route keeps a closed epic shut|t_kt_route_closed_epic"
  "a closed epic gets no thread|t_kt_thread_closed_epic"
  "route gives a child in another repo no step|t_kt_route_other_repo_child"
  "an epic with a child in another repo stops|t_kt_thread_other_repo_child"
  "a parent in another repo makes no run|t_kt_other_repo_parent"
  "a repo spelled in another case is the same repo|t_kt_repo_case"
  "a stack on an open PR names it|t_kt_stack_on_open_pr"
  "a stack on a merged PR stops|t_kt_stack_on_merged_pr"
  "--on takes a PR URL|t_kt_on_pr_url"
  "--on takes a branch name|t_kt_on_branch"
  "a stack PR gh cannot read stops|t_kt_stack_pr_unreadable"
  "a picked step beats the size label|t_kt_pick_thread"
  "a yes writes its label through the writer|t_kt_label_writes"
  "rate writes the rating through the writer|t_kt_rate_writes"
  "rate takes no model and no effort|t_kt_rate_no_model"
  "a ship yes writes its size label|t_kt_label_size"
  "a bad value stops once with the Router's message|t_kt_bad_value"
  "a size with no ship answer stops at the Router|t_kt_size_alone"
  "a text is the thread's whole message|t_kt_text_thread"
  "a ship text takes the Router's model unless one is named|t_kt_text_ship_model"
  "a text with no checkout stops|t_kt_text_no_checkout"
  "a repo with no project is added once|t_kt_adds_project_once"
  "it runs the t3 that T3CODE_CLI_PATH names|t_kt_t3_off_path"
)
