# codex-rules.sh: the cases for hooks/codex-rules.sh, the Codex start hook
# that rebuilds the Codex rules file. tests/run.sh sources this file after
# lib.sh and runs its cases. fake_home gives each case its own HOME.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

# codex_copy: a repo with the hook, and the Codex rules file link.sh wrote
# from its rules/shared.md.
codex_copy() {
  repo; mkdir hooks; cp "$here/../../hooks/codex-rules.sh" hooks/
  bash scripts/link.sh --codex-rules >/dev/null
}

t_codex_rules_rebuilds_copy() {
  # Given: the copy, then Codex's own rules added and not committed
  codex_copy; printf 'Codex rule.\n' > rules/codex.md
  # When
  run bash hooks/codex-rules.sh codex <<<'{"hook_event_name":"SessionStart","source":"startup"}'
  # Then
  eq "exit, stdout, copy" "0||$(printf '# Made by scripts/link.sh from rules. Edit that file, not this one.\n\nRule one.\n\nCodex rule.')" \
    "$code|$out|$(cat "$HOME/.codex/AGENTS.md")"
}

t_codex_rules_keeps_old_copy() {
  # Given: the copy, then Codex's own rules added and the shared rules gone
  codex_copy; printf 'Codex rule.\n' > rules/codex.md; rm rules/shared.md
  # When
  run bash hooks/codex-rules.sh codex <<<'{"hook_event_name":"SessionStart","source":"startup"}'
  # Then
  eq "exit, stdout, copy" "0||$(printf '# Made by scripts/link.sh from rules. Edit that file, not this one.\n\nRule one.')" \
    "$code|$out|$(cat "$HOME/.codex/AGENTS.md")"
}

cases=(
  "codex rules hook rebuilds the copy from rules|t_codex_rules_rebuilds_copy"
  "codex rules hook keeps the old copy when the rebuild fails|t_codex_rules_keeps_old_copy"
)
