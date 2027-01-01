# programs.sh: the case for audit-agent-speed's programs.py.
# tests/run.sh sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
PR="$here/../../../skills/audit-agent-speed/scripts"

t_pr_names_the_program() {
  # Given
  temp_folder
  cat > "$T/commands.json" <<'EOF'
["cd app && pnpm run typecheck 2>&1 | tail -5",
 "grep -rn \"pnpm test\" src",
 "git commit -F - <<'EOF'\nfix: x\n\npytest\nEOF",
 "FOO=1 timeout 60 bash /w/a/tests/run.sh x.sh",
 "until gh pr checks 4; do sleep 15; done"]
EOF
  # When
  run python3 -c 'import json, sys; sys.path.insert(0, sys.argv[1]); from programs import program; print("\n".join(map(program, json.load(open(sys.argv[2])))))' "$PR" "$T/commands.json"
  # Then
  eq names "$(printf '%s\n' "pnpm typecheck" grep "git commit" "bash tests/run.sh" "wait loop")" "$out"
}

cases=("programs: names the program|t_pr_names_the_program")
