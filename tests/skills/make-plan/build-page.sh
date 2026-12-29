# build-page.sh: the cases for make-plan's build_page.py. tests/run.sh sources
# this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

build_page() { run python3 "$here/../../../skills/make-plan/scripts/build_page.py" "$@"; }

# whole_plan: a one-ticket plan with every block the builder needs, as
# $T/plan-acme-shop-42.md. Sets T (the temp folder).
whole_plan() {
  T="$(cd "$(mktemp -d)" && pwd -P)"
  cat > "$T/plan-acme-shop-42.md" <<'EOF'
# Plan: #42 [feat] Export orders as CSV
Size: size/S    Type: feat    Date: 2026-12-01

## Review
Change:   the orders list exports JSON only → it exports CSV too
Approach: a CSV writer beside the JSON one
Blast radius:
  Touches:    orders export
  Dependency: none
  Schema:     none
  API:        none
  Config:     none
  CI:         none
Choices:
  - none
Risks:
  - none
Works when:
  - #1 the export writes CSV
New tests:
  - `export.test.ts` "writes csv": a shop sends out
    a broken file
In:  the CSV export
Out: none

## Change map
None: no part or flow changes.

## File changes
| File | Change | Slices | Note |
|---|---|---|---|
| `src/export.ts` | edited | S1 | writes CSV |

## Facts
Repo: acme/shop        Base: main
Test: npm test         Typecheck: none      Lint: none       Build: none
Run: none              UI: none
Platform: linux
Standards: the code

## Summary
The export writes CSV.

## Proof
| # | Done-when line | Test (file, case) | UI walk | Video | Artifact |
|---|---|---|---|---|---|
| 1 | the export writes CSV | `export.test.ts` "writes csv" | none | none | test |

## Seams
- export: `src/export.ts:1`, the export function

## Slices
Slice 1, proves #1: export
  Reuses: `src/json.ts:3`, writes one order
    as JSON
  Reuses: none, D1
  Change: `src/export.ts:1`, write CSV.
  Test `export.test.ts` "writes csv"
    Given:  one order
    When:   export it
    Then:   `a,b`

## Gates
Slice done: its test green.
Task done:  full suite green.

## Decided
- none

## Out of scope
- none
EOF
}

t_build_page_refuses_no_gates() {
  # Given: a whole plan with its Gates block taken out
  whole_plan
  sed -i.bak '/^## Gates$/,/^Task done:/d' "$T/plan-acme-shop-42.md"
  # When
  build_page "$T/plan-acme-shop-42.md"
  # Then
  eq exit 1 "$code"
  eq stderr "$(printf 'gates: no `Slice done:` line\ngates: no `Task done:` line')" "$err"
  eq page no "$([ -e "$T/plan-acme-shop-42.html" ] && echo yes || echo no)"
}

t_build_page_perf_needs_block() {
  # Given: a whole plan of a perf ticket whose title has no type word
  whole_plan
  sed -i.bak -e 's/^# Plan: .*/# Plan: #42 Orders: the list opens in under a second/' -e 's/Type: feat/Type: perf/' "$T/plan-acme-shop-42.md"
  # When
  build_page "$T/plan-acme-shop-42.md"
  # Then
  eq exit 1 "$code"
  has stderr '## Perf' "$err"
  eq page no "$([ -e "$T/plan-acme-shop-42.html" ] && echo yes || echo no)"
}

t_build_page_refuses_stack() {
  # Given: a whole plan with a Stack block above its Review
  whole_plan
  awk '/^## Review$/ { print "## Stack"; print "| Layer | Issue | Base | Size | Points |"; print "|---|---|---|---|---|"
    print "| 1 | #42 [feat] Export orders as CSV | main | S | 2 |"; print "" } { print }' \
    "$T/plan-acme-shop-42.md" > "$T/stack.md" && mv "$T/stack.md" "$T/plan-acme-shop-42.md"
  # When
  build_page "$T/plan-acme-shop-42.md"
  # Then
  eq exit 1 "$code"
  eq stderr 'stop: plan-acme-shop-42.md has a ## Stack block, a stack of PRs no skill builds now; plan the work again with /make-plan' "$err"
  eq page no "$([ -e "$T/plan-acme-shop-42.html" ] && echo yes || echo no)"
}

t_build_page_builds_whole_plan() {
  # Given
  whole_plan
  # When
  build_page "$T/plan-acme-shop-42.md"
  # Then
  eq exit 0 "$code"
  eq stdout "page: $T/plan-acme-shop-42.html" "$out"
  eq slice '[["`src/json.ts:3`, writes one order as JSON","none, D1"],["`src/export.ts:1`, write CSV."]]' \
    "$(sed -n 's/^const DATA = \(.*\);$/\1/p' "$T/plan-acme-shop-42.html" | jq -c '.slices[0] | [.reuses, .change]')"
}

t_build_page_names_bad_records() {
  # Given: a whole plan with a map part whose grid is empty, a Proof row of 3 cells, and a Proved line with no date
  whole_plan
  python3 - "$T/plan-acme-shop-42.md" <<'EOF'
import sys
path = sys.argv[1]
with open(path, encoding="utf-8") as f:
    text = f.read()
text = text.replace("None: no part or flow changes.",
                    "| Ref | Part | Job | Change | Kind | At | Grid |\n|---|---|---|---|---|---|---|\n"
                    "| M1 | export | writes csv | changed | part | `src/export.ts` | |")
text = text.replace('| 1 | the export writes CSV | `export.test.ts` "writes csv" | none | none | test |',
                    "| 1 | the export writes CSV | none |")
text = text.replace("## Seams", "## Proved\n- P1 the csv lib quotes newlines\n\n## Seams")
with open(path, "w", encoding="utf-8") as f:
    f.write(text)
EOF
  # When
  build_page "$T/plan-acme-shop-42.md"
  # Then
  eq exit 1 "$code"
  has stderr 'M1 grid' "$err"
  has stderr 'proof: row 1 has 3 cells, needs 6' "$err"
  has stderr 'proved: P1 needs' "$err"
  lacks stderr Traceback "$err"
  eq page no "$([ -e "$T/plan-acme-shop-42.html" ] && echo yes || echo no)"
}

t_build_page_refuses_tests_mismatch() {
  # Given: a whole plan whose New tests list names `writes tsv`, while slice 1 holds `writes csv`
  whole_plan
  sed -i.bak '/^New tests:$/,/^In:/s/"writes csv"/"writes tsv"/' "$T/plan-acme-shop-42.md"
  # When
  build_page "$T/plan-acme-shop-42.md"
  # Then
  eq exit 1 "$code"
  has stderr 'writes csv' "$err"
  has stderr 'writes tsv' "$err"
  eq page no "$([ -e "$T/plan-acme-shop-42.html" ] && echo yes || echo no)"
}

cases=(
  "build_page refuses a plan with no Gates|t_build_page_refuses_no_gates"
  "a perf plan with no type word in its title needs a Perf block|t_build_page_perf_needs_block"
  "build_page refuses a plan with a Stack block|t_build_page_refuses_stack"
  "build_page builds a whole plan|t_build_page_builds_whole_plan"
  "build_page names a bad Proof row, Proved line, and grid|t_build_page_names_bad_records"
  "build_page refuses a New tests list its slices do not match|t_build_page_refuses_tests_mismatch"
)
