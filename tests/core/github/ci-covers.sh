# ci-covers.sh: the cases for the core's ci-covers.sh. tests/run.sh
# sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

# wf <file> <line>...: a workflow file in $T/wt/.github/workflows, one line
# per argument, in a new T.
wf() {
  temp_folder
  local f="$T/wt/.github/workflows/$1"; shift
  mkdir -p "$(dirname "$f")"
  printf '%s\n' "$@" > "$f"
}

# ci_yml <on line> <run line>: the passing case's ci.yml, with its trigger
# line and its step line given.
ci_yml() {
  wf ci.yml "$1" 'jobs:' '  test:' '    runs-on: ubuntu-latest' '    steps:' "$2"
}

# pr_yml <line>...: ci.yml on pull_request, with the lines under its jobs.
pr_yml() { wf ci.yml 'on: pull_request' 'jobs:' "$@"; }

covers() { run bash "$here/../../../core/github/ci-covers.sh" "$T/wt" main -- "$@"; }

# branch_yml <filter lines> <file>...: a repo whose base commit holds ci.yml,
# on pull_request with the filter lines under it and a run of pnpm test, and a
# branch commit that adds each file. Sets base to the base commit.
branch_yml() {
  local filter="$1" f; shift
  repo
  mkdir -p .github/workflows
  printf '%s\n' 'on:' '  pull_request:' "$filter" 'jobs:' '  t:' '    steps:' '      - run: pnpm test' > .github/workflows/ci.yml
  git add .github; git commit -qm ci; base="$(git rev-parse HEAD)"
  for f in "$@"; do mkdir -p "$(dirname "$f")"; echo x > "$f"; git add "$f"; done
  git commit -qm change
}

covers_branch() { run bash "$here/../../../core/github/ci-covers.sh" "$R" "$base" -- "$@"; }

t_cc_names_the_workflow() {
  # Given
  ci_yml 'on: pull_request' '      - run: pnpm test'
  # When
  covers 'pnpm test' 'pnpm lint'
  # Then
  eq exit 0 "$code"
  eq stdout "ci ci.yml · pnpm test
here · pnpm lint" "$out"
}

t_cc_longer_command() {
  # Given
  ci_yml 'on: pull_request' '      - run: pnpm test:e2e'
  # When
  covers 'pnpm test'
  # Then
  eq stdout "here · pnpm test" "$out"
}

t_cc_push_only() {
  # Given
  ci_yml 'on: push' '      - run: pnpm test'
  # When
  covers 'pnpm test'
  # Then
  eq stdout "here · pnpm test" "$out"
}

t_cc_no_workflows() {
  # Given
  temp_folder; mkdir -p "$T/wt"
  # When
  covers 'pnpm test'
  # Then
  eq exit 0 "$code"
  eq stdout "here · pnpm test" "$out"
}

t_cc_job_if_repro() {
  # Given: the issue's repro
  pr_yml '  test:' "    if: github.base_ref == 'release'" \
    '    runs-on: ubuntu-latest' '    steps:' '      - run: pnpm test'
  # When
  covers 'pnpm test'
  # Then
  eq exit 0 "$code"
  eq stdout "here · pnpm test" "$out"
}

t_cc_job_if_each_step() {
  # Given
  pr_yml '  test:' '    runs-on: ubuntu-latest' \
    "    if: github.event_name == 'push'" '    steps:' '      - run: pnpm lint' '      - run: pnpm test' \
    '  build:' '    runs-on: ubuntu-latest' '    steps:' '      - run: pnpm build'
  # When
  covers 'pnpm lint' 'pnpm test' 'pnpm build'
  # Then
  eq stdout "here · pnpm lint
here · pnpm test
ci ci.yml · pnpm build" "$out"
}

t_cc_if_always() {
  # Given
  pr_yml '  test:' '    if: always()' '    runs-on: ubuntu-latest' \
    '    steps:' '      - run: pnpm test'
  # When
  covers 'pnpm test'
  # Then
  eq stdout "here · pnpm test" "$out"
}

t_cc_step_if() {
  # Given
  pr_yml '  test:' '    runs-on: ubuntu-latest' '    steps:' \
    "      - if: github.event_name == 'push'" '        run: pnpm lint' \
    '      - run: pnpm test' "        if: github.event_name == 'push'" '      - run: pnpm build'
  # When
  covers 'pnpm lint' 'pnpm test' 'pnpm build'
  # Then
  eq stdout "here · pnpm lint
here · pnpm test
ci ci.yml · pnpm build" "$out"
}

t_cc_step_if_bare_dash() {
  # Given
  pr_yml '  test:' '    runs-on: ubuntu-latest' '    steps:' \
    '      -' '        if: false' '        run: pnpm lint' '      -' '        run: pnpm test'
  # When
  covers 'pnpm lint' 'pnpm test'
  # Then
  eq stdout "here · pnpm lint
ci ci.yml · pnpm test" "$out"
}

t_cc_pr_filter() {
  local k
  for k in branches branches-ignore types; do
    # Given
    wf ci.yml 'on:' '  pull_request:' "    $k: [release]" 'jobs:' '  test:' '    runs-on: ubuntu-latest' \
      '    steps:' '      - run: pnpm lint' '      - run: pnpm test'
    # When
    covers 'pnpm lint' 'pnpm test'
    # Then
    eq "stdout ($k)" "here · pnpm lint
here · pnpm test" "$out"
  done
}

t_cc_pr_inline_filter() {
  local v
  for v in '{branches: [main]}' '{types: [opened]}'; do
    # Given: the issue's repro
    wf ci.yml 'on:' "  pull_request: $v" 'jobs:' '  t:' '    steps:' '      - run: pnpm test'
    # When
    covers 'pnpm test'
    # Then
    eq "stdout ($v)" "here · pnpm test" "$out"
  done
}

t_cc_needs_chain() {
  # Given
  pr_yml '  a:' '    if: false' '    steps:' '      - run: pnpm lint' \
    '  b:' '    needs: a' '    steps:' '      - run: pnpm build' \
    '  t:' '    needs: b' '    steps:' '      - run: pnpm test'
  # When
  covers 'pnpm test'
  # Then
  eq stdout "here · pnpm test" "$out"
}

t_cc_needs_chain_reversed() {
  # Given: each job above the job it needs, so one pass down the file is not enough
  pr_yml '  t:' '    needs: b' '    steps:' '      - run: pnpm test' \
    '  b:' '    needs: a' '    steps:' '      - run: pnpm build' \
    '  a:' '    if: false' '    steps:' '      - run: pnpm lint'
  # When
  covers 'pnpm test'
  # Then
  eq stdout "here · pnpm test" "$out"
}

# needs_yml <if line of job a, or empty> <needs line of job b, or empty>
# <needs line>...: ci.yml with jobs a (step pnpm lint), b (step pnpm
# build), and t (step pnpm test), t's needs given as one or more lines.
needs_yml() {
  local aif="$1" bneeds="$2"; shift 2
  local a=('  a:') b=('  b:')
  [ -z "$aif" ] || a+=("$aif")
  [ -z "$bneeds" ] || b+=("$bneeds")
  pr_yml "${a[@]}" '    steps:' '      - run: pnpm lint' \
    "${b[@]}" '    steps:' '      - run: pnpm build' \
    '  t:' "$@" '    steps:' '      - run: pnpm test'
}

# The forms of t's needs, one a line, the block list's lines split on |.
# Each list names a last, so a reader that keeps only the first name fails.
needs_forms=('    needs: a' '    needs: [b, a]' '    needs:|      - b|      - a' '    needs:|      [b, a]')

# each_form <if line of job a> <needs line of job b> <lines wanted> <form>...:
# for each form of t's needs, the lines `pnpm test` and `pnpm build` get.
each_form() {
  local aif="$1" bneeds="$2" want="$3" f lines; shift 3
  for f in "$@"; do
    # Given
    IFS='|' read -r -a lines <<<"$f"
    needs_yml "$aif" "$bneeds" "${lines[@]}"
    # When
    covers 'pnpm test' 'pnpm build'
    # Then
    eq "stdout ($f)" "$want" "$out"
  done
}

t_cc_needs_forms() {
  each_form '    if: false' '' "here · pnpm test
ci ci.yml · pnpm build" "${needs_forms[@]}"
}

t_cc_needs_no_if() {
  each_form '' '    needs: a' "ci ci.yml · pnpm test
ci ci.yml · pnpm build" "${needs_forms[@]}"
}

t_cc_needs_next_line() {
  each_form '    if: false' '' "here · pnpm test
ci ci.yml · pnpm build" '    needs:|      a' '    needs:|      -|        a'
}

t_cc_job_quoted_keys() {
  local k
  for k in '"needs": a' "'needs': a"; do
    # Given
    needs_yml '    if: false' '' "    $k"
    # When
    covers 'pnpm test'
    # Then
    eq "stdout ($k)" "here · pnpm test" "$out"
  done
  for k in '"if": false' "'if': false"; do
    # Given
    needs_yml "    $k" '' '    needs: a'
    # When
    covers 'pnpm test'
    # Then
    eq "stdout ($k)" "here · pnpm test" "$out"
  done
}

t_cc_quoted_step_keys() {
  local k
  for k in '"if": false' "'if': false" '"if" : false'; do
    # Given
    pr_yml '  t:' '    steps:' '      - run: pnpm test' "        $k"
    # When
    covers 'pnpm test'
    # Then
    eq "stdout ($k)" "here · pnpm test" "$out"
  done
  # Given
  pr_yml '  t:' '    "steps":' '      - run: pnpm test' '        if: false'
  # When
  covers 'pnpm test'
  # Then
  eq 'stdout ("steps":)' "here · pnpm test" "$out"
  for k in '    "steps":' '    steps:'; do
    # Given
    pr_yml '  t:' "$k" '      - run: pnpm test'
    # When
    covers 'pnpm test'
    # Then
    eq "stdout ($k, no if)" "ci ci.yml · pnpm test" "$out"
  done
  # Given
  wf ci.yml 'on: pull_request' '"jobs":' '  t:' '    if: false' '    steps:' '      - run: pnpm test'
  # When
  covers 'pnpm test'
  # Then
  eq 'stdout ("jobs":)' "here · pnpm test" "$out"
  # Given
  wf ci.yml 'on: pull_request' '"jobs":' '  t:' '    steps:' '      - run: pnpm test'
  # When
  covers 'pnpm test'
  # Then
  eq 'stdout ("jobs":, no if)' "ci ci.yml · pnpm test" "$out"
}

t_cc_needs_unknown_job() {
  # Given
  needs_yml '' '    needs: a' '    needs: c'
  # When
  covers 'pnpm test'
  # Then
  eq stdout "here · pnpm test" "$out"
}

t_cc_paths_ignore_code() {
  # Given
  branch_yml "    paths-ignore: ['**/*.md', 'docs/**']" src/a.ts
  # When
  covers_branch 'pnpm test'
  # Then
  eq exit 0 "$code"
  eq stdout "ci ci.yml · pnpm test" "$out"
}

t_cc_paths_ignore_docs() {
  # Given
  branch_yml "    paths-ignore: ['**/*.md', 'docs/**']" docs/a.md
  # When
  covers_branch 'pnpm test'
  # Then
  eq exit 0 "$code"
  eq stdout "here · pnpm test" "$out"
}

t_cc_pattern_unknown() {
  # Given
  branch_yml "    paths-ignore: ['!src/**']" src/a.ts
  # When
  covers_branch 'pnpm test'
  # Then
  eq exit 0 "$code"
  eq stdout "here · pnpm test" "$out"
}

t_cc_paths_named() {
  # Given: the block list form
  branch_yml "$(printf '%s\n' '    paths:' "      - 'src/**'")" src/a.ts
  # When
  covers_branch 'pnpm test'
  # Then
  eq exit 0 "$code"
  eq stdout "ci ci.yml · pnpm test" "$out"
}

t_cc_paths_none() {
  # Given
  branch_yml "    paths: ['src/**']" docs/a.md
  # When
  covers_branch 'pnpm test'
  # Then
  eq exit 0 "$code"
  eq stdout "here · pnpm test" "$out"
}

t_cc_marker_covers_job() {
  # Given
  pr_yml '  prep:' '    if: false' '    steps:' '      - run: echo ok' \
    '  test:' '    # gate: pnpm test' '    # gate: pnpm lint' \
    "    if: needs.changes.outputs.check == 'true'" '    needs: prep' \
    '    steps:' '      - if: always()' '        run: pnpm test --shard=1/2' \
    '  build:' '    if: false' '    steps:' '      - run: pnpm build'
  # When
  covers 'pnpm test' 'pnpm lint' 'pnpm test:e2e' 'pnpm build'
  # Then
  eq exit 0 "$code"
  eq stdout "ci ci.yml · pnpm test
ci ci.yml · pnpm lint
here · pnpm test:e2e
here · pnpm build" "$out"
}

t_cc_marker_workflow_filters() {
  # Given: push-only workflow with a marker
  wf ci.yml 'on: push' 'jobs:' '  test:' '    # gate: pnpm test' '    steps:' '      - run: pnpm test'
  # When
  covers 'pnpm test'
  # Then
  eq exit 0 "$code"
  eq stdout "here · pnpm test" "$out"

  # Given: paths-filtered workflow with a marker, branch touches only docs
  repo
  mkdir -p .github/workflows
  printf '%s\n' 'on:' '  pull_request:' "    paths: ['src/**']" 'jobs:' '  t:' \
    '    # gate: pnpm test' '    steps:' '      - run: pnpm test' > .github/workflows/ci.yml
  git add .github; git commit -qm ci; base="$(git rev-parse HEAD)"
  mkdir -p docs; echo x > docs/a.md; git add docs/a.md; git commit -qm change
  # When
  covers_branch 'pnpm test'
  # Then
  eq exit 0 "$code"
  eq stdout "here · pnpm test" "$out"
}

t_cc_marker_in_block_scalar() {
  # Given
  pr_yml '  test:' '    steps:' \
    '      - run: |' '          # gate: pnpm test' '          echo ok' \
    '      - run: >' '          # gate: pnpm test' '          echo ok' \
    '      - uses: actions/github-script@v7' '        with:' '          script: |' \
    '            # gate: pnpm test' '            console.log(1)'
  # When
  covers 'pnpm test'
  # Then
  eq exit 0 "$code"
  eq stdout "here · pnpm test" "$out"
}

t_cc_marker_outside_or_inline() {
  # Given
  wf ci.yml 'on: pull_request' '# gate: pnpm test' 'jobs:' '  # gate: pnpm test' \
    '  prep:' '    runs-on: ubuntu-latest # gate: pnpm test' \
    '    # gate:' '    # gate:   ' '    steps:' '      - run: echo ok' \
    '  # gate: pnpm test' \
    '  test:' '    steps:' '      - run: echo ok' \
    '# gate: pnpm test'
  # When
  covers 'pnpm test'
  # Then
  eq exit 0 "$code"
  eq stdout "here · pnpm test" "$out"
}

cases=(
  "names the workflow that runs a Gate, in the Gates' order|t_cc_names_the_workflow"
  "a longer command is not the Gate|t_cc_longer_command"
  "a push-only workflow covers nothing|t_cc_push_only"
  "no workflows folder covers nothing|t_cc_no_workflows"
  "the issue's repro: a job if makes the Gate run here|t_cc_job_if_repro"
  "a job if sends each Gate of its steps here|t_cc_job_if_each_step"
  "if: always() counts like any if|t_cc_if_always"
  "a step if, before or after its run, sends only that step here|t_cc_step_if"
  "a step if under a bare dash sends only that step here|t_cc_step_if_bare_dash"
  "a branches or types filter under pull_request sends every Gate here|t_cc_pr_filter"
  "the issue's repro: a filter on the pull_request line sends the Gate here|t_cc_pr_inline_filter"
  "needs through a chain to a job with an if sends the Gate here|t_cc_needs_chain"
  "a chain whose jobs come before the jobs they need sends the Gate here|t_cc_needs_chain_reversed"
  "each form of needs is read|t_cc_needs_forms"
  "needs with no if in the chain leaves the Gate to CI|t_cc_needs_no_if"
  "a needs name on the line under the key, bare or after a bare dash, is read|t_cc_needs_next_line"
  "a quoted needs or if key on a job counts|t_cc_job_quoted_keys"
  "a quoted if, steps, or jobs key counts|t_cc_quoted_step_keys"
  "needs on a job not in the file sends the Gate here|t_cc_needs_unknown_job"
  "a paths-ignore filter leaves the Gate to CI when the branch changes a file it does not ignore|t_cc_paths_ignore_code"
  "a paths-ignore filter sends the Gate here when the branch changes only ignored files|t_cc_paths_ignore_docs"
  "a pattern form it cannot read sends the Gate here|t_cc_pattern_unknown"
  "a paths filter leaves the Gate to CI when the branch changes a file it names|t_cc_paths_named"
  "a paths filter sends the Gate here when the branch changes none of its files|t_cc_paths_none"
  "a job marker covers exact Gates despite if, needs, and shards|t_cc_marker_covers_job"
  "a marker still respects workflow pull_request trigger and paths filters|t_cc_marker_workflow_filters"
  "a marker inside a block scalar is not read as a comment|t_cc_marker_in_block_scalar"
  "a marker outside a job, inline after text, or empty covers nothing|t_cc_marker_outside_or_inline"
)
