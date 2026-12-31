# common.sh: what build-in-cloud's scripts share. Source it; it defines
# functions and runs nothing.

# usage_text: the comment at the top of the script that runs, as its usage.
usage_text() { awk 'NR > 1 && !/^#/ { exit } NR > 1 { sub(/^# ?/, ""); print }' "$0"; }

# stamp: each non-empty line of stdin, with the time in front.
stamp() {
  local line
  while IFS= read -r line; do
    [[ -z "$line" ]] || echo "[$(date +%H:%M)] $line"
  done
}
