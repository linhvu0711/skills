# codex-usage.sh: the cases for the core's launch/codex_usage.py, which says
# whether Codex has quota left. tests/run.sh sources this file after lib.sh
# and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

CU="$here/../../../core/launch/codex_usage.py"

# cu_run <true|false>: codex_usage.py with a fake codex first on PATH, whose
# app server reads the three messages, then gives that ordinaryUsageAllowed.
cu_run() {
  T="$(mktemp -d)"
  cat > "$T/codex" <<SH
#!/usr/bin/env bash
for _ in 1 2 3; do read -r _; done
echo '{"id":1,"result":{}}'
echo '{"id":2,"result":{"ordinaryUsageAllowed":$1}}'
SH
  chmod +x "$T/codex"
  run env PATH="$T:$PATH" python3 "$CU"
}

t_cu_out() {
  # Given: a Codex that allows no more use
  # When
  cu_run false
  # Then
  eq exit 0 "$code"
  eq stdout CODEX=out "$out"
}

t_cu_ok() {
  # Given: a Codex that allows use
  # When
  cu_run true
  # Then
  eq exit 0 "$code"
  eq stdout CODEX=ok "$out"
}

cases=(
  "it says out when Codex allows no more use|t_cu_out"
  "it says ok while Codex has quota|t_cu_ok"
)
