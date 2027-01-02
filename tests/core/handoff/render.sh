# render.sh: the case for the core's handoff text. tests/run.sh sources this
# file after lib.sh and runs its case.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

RENDER="$here/../../../core/handoff/render.sh"

t_render_under_limit() {
  # Given: the repo's own templates
  temp_folder
  local executor text n long=""
  # When: each executor's texts are printed
  for executor in devin cursor local; do
    for text in rules pr-rules prompt; do
      run bash "$RENDER" "$executor" "$text"
      eq "$executor $text exit" 0 "$code"
      # UTF-8 continuation bytes come off, so this counts characters in any locale.
      n="$(LC_ALL=C tr -d '\200-\277' < "$T/out" | wc -c | tr -d ' ')"
      if [ "$n" -gt 30000 ]; then long="$long$executor $text: $n;"; fi
    done
  done
  # Then
  eq "texts over 30000 characters" "" "$long"
}

cases=(
  "each handoff text is under 30,000 characters|t_render_under_limit"
)
