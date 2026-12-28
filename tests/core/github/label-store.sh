# label-store.sh: the cases for the core's github/label_store.py, the Label
# store, seen through the fake gh, which points the store at $T/labels.json
# and fixes its day. tests/run.sh sources this file after lib.sh and runs its
# cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

LS="$here/../../../core/github/label_store.py"

# lst_go <args...>: the store script with these args.
lst_go() { run python3 "$LS" "$@"; }

# lst_hold: a background python3 that holds the store's lock; it returns once
# the lock is held. lst_let_go lets it go, once.
lst_hold() {
  mkfifo "$T/held" "$T/let-go"
  python3 -c 'import fcntl, sys
fd = open(sys.argv[1], "a")
fcntl.flock(fd, fcntl.LOCK_EX)
open(sys.argv[2], "w").write("held\n")
open(sys.argv[3]).readline()' "$T/labels.json.lock" "$T/held" "$T/let-go" & hold_pid=$!
  read -r _ <"$T/held"
}
lst_let_go() { echo go >"$T/let-go"; wait "$hold_pid"; }

# lst_race <hold file> <first args> <second args>: two writes that overlap at
# the seam. The first runs in the background until the fake gh holds its call
# on the named pipe $FAKE_GH/<hold file>; the second runs to its end; then the
# first goes on, and the case waits for it.
lst_race() {
  local pid
  mkfifo "$FAKE_GH/$1"
  # shellcheck disable=SC2086 # each args string is the command's words
  python3 "$LS" $2 >"$T/first.out" 2>"$T/first.err" & pid=$!
  # Opening the pipe returns once the held call opens it.
  exec 3>"$FAKE_GH/$1"
  # shellcheck disable=SC2086
  lst_go $3
  echo go >&3; exec 3>&-
  wait "$pid"
}

# lst_import: GitHub's open issues of a repo: #12 with two of our labels in
# other cases and one of a maintainer's, #13 with none of ours.
lst_import() {
  printf '%s\n' '[{"number":12,"labels":[{"name":"Size/S"},{"name":"queue"},{"name":"P1"}]},{"number":13,"labels":[{"name":"wontfix"}]}]' > "$FAKE_GH/repo.json"
}

t_lst_import_once() {
  # Given
  fake_gh; lst_import
  # When
  lst_go show acme/app; first="$out"
  lst_go show acme/app
  # Then
  eq "first read and import calls" '{"12":["p1","size/S"]}|1' "$first|$(cat "$FAKE_GH/repo.calls")"
}

t_lst_read_only_repo() {
  # Given: GitHub refuses every label write, as to a read-only login
  fake_gh; echo '[]' > "$FAKE_GH/repo.json"
  echo 'HTTP 403: Must have admin rights to Repository.' > "$FAKE_GH/issue-edit.fail"
  echo 'HTTP 403: Must have admin rights to Repository.' > "$FAKE_GH/label-create.fail"
  # When
  lst_go add acme/app 12 size/S difficulty/easy
  lst_go show acme/app 12
  # Then
  eq "labels and GitHub writes" '{"12":["difficulty/easy","size/S"]}|' \
    "$out|$(grep -hE 'label create|--label|--add-label|--remove-label|--assignee' "$FAKE_GH"/*.args || true)"
}

t_lst_add_swaps_group() {
  # Given
  fake_gh; echo '[]' > "$FAKE_GH/repo.json"; lst_go add acme/app 12 bug p1 size/S type/fix
  # When
  lst_go add acme/app 12 size/M p2 ready-to-build type/perf
  # Then
  eq stdout '{"12":["bug","p2","ready-to-build","size/M","type/perf"]}' "$out"
}

t_lst_add_twice() {
  # Given
  fake_gh; echo '[]' > "$FAKE_GH/repo.json"
  # When
  lst_go add acme/app 12 size/S; lst_go add acme/app 12 size/S
  lst_go show acme/app
  # Then
  eq show '{"12":["size/S"]}' "$out"
}

t_lst_import_fails() {
  # Given
  fake_gh; lst_import; echo 'HTTP 404: Not Found' > "$FAKE_GH/repo.1.fail"
  # When
  lst_go show acme/app; first="$code|$(grep -c 'HTTP 404: Not Found' <<<"$err")|$([ -e "$T/labels.json" ] && echo store || echo none)"
  lst_go show acme/app
  # Then
  eq "first and second read" '1|1|none|{"12":["p1","size/S"]}' "$first|$out"
}

t_lst_corrupt_store() {
  # Given: a store cut off mid-file, and one of the wrong shape
  fake_gh; echo '[]' > "$FAKE_GH/repo.json"
  local s got=""
  for s in '{"acme/app": ' '{"acme/app":{"issues":[]}}'; do
    printf '%s' "$s" > "$T/labels.json"
    # When
    lst_go show acme/app
    got="$got$code:$(grep -c "$T/labels.json" <<<"$err"):$(cat "$T/labels.json")|"
  done
  # Then
  eq "each read" '1:1:{"acme/app": |1:1:{"acme/app":{"issues":[]}}|' "$got"
}

t_lst_unknown_label() {
  # Given
  fake_gh; echo '[]' > "$FAKE_GH/repo.json"; lst_go add acme/app 12 bug p1 size/S
  cp "$T/labels.json" "$T/before.json"
  # When
  lst_go add acme/app 12 size/Q
  # Then
  local n missing=""
  for n in size/Q seed bug manual waiting ready-to-build p0 p1 p2 p3 size/XS size/S size/M size/L size/XL size/XXL difficulty/easy difficulty/medium difficulty/hard; do
    case "$err" in *"$n"*) ;; *) missing="$missing $n" ;; esac
  done
  eq "exit, missing names, store" "2||same" "$code|$missing|$(cmp -s "$T/labels.json" "$T/before.json" && echo same)"
}

t_lst_busy_stops() {
  # Given
  fake_gh; echo '[]' > "$FAKE_GH/repo.json"; lst_go add acme/app 12 bug p1 size/S
  cp "$T/labels.json" "$T/before.json"; lst_hold
  # When
  lst_go add acme/app 12 size/M
  lst_let_go
  # Then
  eq "exit, lock named, store" "1|named|same" \
    "$code|$(case "$err" in *"$T/labels.json.lock"*) echo named ;; esac)|$(cmp -s "$T/labels.json" "$T/before.json" && echo same)"
}

t_lst_busy_waits() {
  # Given
  fake_gh; echo '[]' > "$FAKE_GH/repo.json"; lst_go add acme/app 12 bug p1 size/S
  lst_hold; mkfifo "$T/add.err"
  # When: the add waits; its waiting line is the signal to let the lock go
  python3 "$LS" add acme/app 12 size/M >"$T/add.out" 2>"$T/add.err" & local pid=$! rc=0
  read -r _ <"$T/add.err"
  lst_let_go
  wait "$pid" || rc=$?
  lst_go show acme/app 12
  # Then
  eq "add exit and labels" '0|{"12":["bug","p1","size/M"]}' "$rc|$out"
}

t_lst_two_writes_land() {
  # Given: acme/web imported with call 1, so acme/app's import is call 2
  fake_gh; echo '[]' > "$FAKE_GH/repo.json"; lst_go add acme/web 1 seed
  # When
  lst_race repo.2.hold "add acme/app 12 size/S" "add acme/web 7 bug"
  # Then
  lst_go show acme/app; app="$out"
  lst_go show acme/web
  eq "both repos" '{"12":["size/S"]}|{"1":["seed"],"7":["bug"]}' "$app|$out"
}

t_lst_import_loses_race() {
  # Given
  fake_gh; echo '[]' > "$FAKE_GH/repo.json"
  # When: the second add imports with call 2 while the first waits in call 1
  lst_race repo.1.hold "add acme/app 12 size/S" "add acme/app 13 bug"
  # Then
  lst_go show acme/app
  eq show '{"12":["size/S"],"13":["bug"]}' "$out"
}

t_lst_set_replaces() {
  # Given
  fake_gh; echo '[]' > "$FAKE_GH/repo.json"; lst_go add acme/app 12 bug p1
  # When
  lst_go set acme/app 12 size/M
  # Then
  eq stdout '{"12":["size/M"]}' "$out"
}

t_lst_remove_one() {
  # Given
  fake_gh; echo '[]' > "$FAKE_GH/repo.json"; lst_go add acme/app 12 bug p1
  # When
  lst_go remove acme/app 12 p1
  # Then
  eq stdout '{"12":["bug"]}' "$out"
}

# lst_swept: #12 and #13 in the store on the fixed day; the sweep's answer
# gives #12 closed and #13 open.
lst_swept() {
  echo '[]' > "$FAKE_GH/repo.json"
  lst_go add acme/app 12 size/S
  lst_go add acme/app 13 bug
  printf '%s\n' '{"data":{"repository":{"i12":{"state":"CLOSED"},"i13":{"state":"OPEN"}}}}' > "$FAKE_GH/graphql.json"
}

t_lst_sweep_once() {
  # Given
  fake_gh; lst_swept
  # When
  GH_LABEL_STORE_TODAY=2026-12-15 lst_go show acme/app; first="$out"
  GH_LABEL_STORE_TODAY=2026-12-15 lst_go show acme/app
  # Then
  eq "first read and sweep calls" '{"13":["bug"]}|1' "$first|$(cat "$FAKE_GH/graphql.calls")"
}

t_lst_sweep_fails() {
  # Given
  fake_gh; lst_swept
  echo 'error connecting to api.github.com' > "$FAKE_GH/graphql.1.fail"
  # When
  GH_LABEL_STORE_TODAY=2026-12-15 lst_go show acme/app; first="$code|$out"
  GH_LABEL_STORE_TODAY=2026-12-15 lst_go show acme/app
  # Then
  eq "first and second read" '0|{"12":["size/S"],"13":["bug"]}|{"13":["bug"]}' "$first|$out"
}

t_lst_sweep_loses_race() {
  # Given: #12 reopened between the two sweep calls.
  fake_gh; echo '[]' > "$FAKE_GH/repo.json"
  lst_go add acme/app 12 size/S
  echo '{"data":{"repository":{"i12":{"state":"CLOSED"}}}}' > "$FAKE_GH/graphql.1.json"
  echo '{"data":{"repository":{"i12":{"state":"OPEN"}}}}' > "$FAKE_GH/graphql.2.json"
  export GH_LABEL_STORE_TODAY=2026-12-15
  # When
  lst_race graphql.1.hold "show acme/app" "add acme/app 12 bug"
  # Then
  lst_go show acme/app
  eq stdout '{"12":["bug","size/S"]}' "$out"
}

cases=(
  "a first read copies our labels from GitHub, once|t_lst_import_once"
  "an add on a read-only repo writes only the store|t_lst_read_only_repo"
  "an add swaps the label of its group|t_lst_add_swaps_group"
  "an add twice ends in one state|t_lst_add_twice"
  "an import that fails stops, and the next read tries again|t_lst_import_fails"
  "a corrupt store stops and is left as it was|t_lst_corrupt_store"
  "an unknown label is refused|t_lst_unknown_label"
  "a busy store stops and names the lock|t_lst_busy_stops"
  "a write waits for a busy store|t_lst_busy_waits"
  "two writes at once both land|t_lst_two_writes_land"
  "an import that loses the race keeps the other write|t_lst_import_loses_race"
  "set makes the issue's labels the ones named|t_lst_set_replaces"
  "remove takes one label off|t_lst_remove_one"
  "the first read of a day drops closed issues, once|t_lst_sweep_once"
  "a sweep that fails keeps the store, and the next read sweeps|t_lst_sweep_fails"
  "a sweep that loses the race drops nothing|t_lst_sweep_loses_race"
)
