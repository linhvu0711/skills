# api.sh: the one way build-in-cloud's adapters call their service's HTTP
# API. Source it after core/die.sh; it defines one function and runs nothing.
#
# api_call <base-url> <key> <error-filter> <METHOD> <PATH> [JSON]: sends the
# request with the key as a bearer token, and JSON as the body when given.
# A 2xx status: the body on stdout. Any other status: `stop: HTTP <code> on
# <METHOD> <PATH>: <text>` on stderr, exit 1, where <text> is what the jq
# <error-filter> reads from the body, left out when it reads nothing.
#
# A call inside $(...) stops only that subshell, so a caller there adds
# `|| exit 1`.
api_call() {
  local base="$1" key="$2" filter="$3" method="$4" path="$5" data="${6:-}" res code body why
  local -a args=(-sS -w '\n%{http_code}' -X "$method" -H "Authorization: Bearer $key")
  [ -z "$data" ] || args+=(-H 'Content-Type: application/json' -d "$data")
  # The status comes on the last line, so no temp file is needed: a sourced
  # helper sets no trap, see docs/adr/0051-a-sourced-helper-sets-no-trap.md
  res=$(curl "${args[@]}" "$base$path")
  code="${res##*$'\n'}"
  body="${res%$'\n'*}"
  if [[ "$code" != 2* ]]; then
    why=$(jq -r "$filter" <<<"$body" 2>/dev/null || true)
    die "HTTP $code on $method $path${why:+: $why}"
  fi
  printf '%s\n' "$body"
}
