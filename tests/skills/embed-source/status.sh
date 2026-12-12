# status.sh: the cases for embed-source's scripts/status.sh.
# tests/run.sh sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

# The status script, and the manifest template a project starts from.
ES_STATUS="$here/../../../skills/embed-source/scripts/status.sh"
ES_STATUS_MANIFEST="$here/../../../skills/embed-source/templates/repos-readme.md"

# es_status_project <installed>: a project in $P with zod synced at v3.1.0,
# embedded 3.1.0, its README row at 3.1.0, <installed> in node_modules, and
# no idiom file.
es_status_project() {
  T="$(cd "$(mktemp -d)" && pwd -P)"; P="$T/proj"
  mkdir -p "$P/repos/zod" "$P/node_modules/zod"
  cp "$ES_STATUS_MANIFEST" "$P/repos/README.md"
  printf '| zod | zod | https://example.invalid/zod.git | v3.1.0 | package.json |\n' >> "$P/repos/README.md"
  printf 'v3.1.0' > "$P/repos/zod/.embed-source-ref"
  printf '{"version":"3.1.0"}\n' > "$P/repos/zod/package.json"
  jq -n --arg v "$1" '{version: $v}' > "$P/node_modules/zod/package.json"
  printf '<!-- embed-source:start -->\n| zod | 3.1.0 |\n<!-- embed-source:end -->\n' > "$P/README.md"
}

t_es_status_synced() {
  # Given: zod synced, embedded, installed, and in the README at 3.1.0, no idiom file
  es_status_project 3.1.0
  # When
  run bash "$ES_STATUS" "$P"
  # Then
  eq exit 0 "$code"
  eq stdout "lib=zod prefix=repos/zod synced=yes embedded=3.1.0 installed=3.1.0 ref=v3.1.0 readme=3.1.0 drift=no" "$out"
}

t_es_status_drift() {
  # Given: the same project with zod 3.2.0 installed
  es_status_project 3.2.0
  # When
  run bash "$ES_STATUS" "$P"
  # Then
  eq exit 0 "$code"
  eq stdout "lib=zod prefix=repos/zod synced=yes embedded=3.1.0 installed=3.2.0 ref=v3.1.0 readme=3.1.0 drift=yes" "$out"
}

cases=(
  "embed-source status: a synced lib with no idiom file is not drift|t_es_status_synced"
  "embed-source status: a lib behind its install is drift|t_es_status_drift"
)
