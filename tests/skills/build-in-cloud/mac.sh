# mac.sh: the cases for build-in-cloud's Namespace Mac script, driven through the
# fake nsc and the fake gh of lib.sh. tests/run.sh sources this file after
# lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

mac() { run env HOME="$T/home" CURSOR_API_KEY=crsr_k bash "$here/../../../skills/build-in-cloud/scripts/mac.sh" "$@"; }

# macs: the row file mac.sh keeps. row_with <mac>: writes the one row of bc-1
# on ho-1, its Mac <mac>.
macs() { cat "$T/home/.config/build-in-cloud/cursor-macs.tsv"; }
row_with() {
  mkdir -p "$T/home/.config/build-in-cloud"
  printf 'bc-1\tho-1\t%s\thttps://github.com/o/r\tmain\t%s\n' "$wid" "$1" > "$T/home/.config/build-in-cloud/cursor-macs.tsv"
}

# The line mac.sh prints when it cannot destroy mac-1.
not_given_back="stop: could not destroy mac-1 (Failed: timeout). It still runs and costs money until you destroy it by hand: nsc destroy mac-1 --force"

wid=0f0e0d0c-0b0a-4908-8706-050403020100

t_mac_rent_starts_worker() {
  fake_nsc
  echo "$wid" > "$FAKE_NSC/3.out"
  mac rent ho-1 https://github.com/o/r main -- printf 'bc-1\tu\n'
  eq exit 0 "$code"
  eq stdout "bc-1	u" "$out"
  has "create" "--duration 4h" "$(sed -n 1p "$FAKE_NSC/calls")"
  has "keys go by stdin" "export GH_TOKEN=gho_secret" "$(cat "$FAKE_NSC/stdin.2")"
  has "keys go by stdin" "export CURSOR_API_KEY=crsr_k" "$(cat "$FAKE_NSC/stdin.2")"
  has "worker" "agent worker --management-addr 127.0.0.1:47199 start --name ho-1" "$(sed -n '3,$p' "$FAKE_NSC/calls")"
  has "ready check" "http://127.0.0.1:47199/readyz" "$(sed -n '3,$p' "$FAKE_NSC/calls")"
  has "clone at base" "--branch main https://github.com/o/r.git r" "$(sed -n '3,$p' "$FAKE_NSC/calls")"
  lacks "nsc commands" gho_secret "$(cat "$FAKE_NSC/calls")"
  lacks "nsc commands" crsr_k "$(cat "$FAKE_NSC/calls")"
  lacks "nsc commands" '> ~/.cursor/agent-cli-state' "$(cat "$FAKE_NSC/calls")"
}

t_mac_renew_keeps_worker_id() {
  fake_nsc
  echo "$wid" > "$FAKE_NSC/3.out"
  row_with -
  mac renew bc-1 -- true
  eq exit 0 "$code"
  has "state written before start" '{"version":1,"workerIdsByDisplayName":{"%s":"%s"}}' "$(sed -n '3,$p' "$FAKE_NSC/calls")"
  has "the ID" "ho-1 $wid > ~/.cursor/agent-cli-state.json" "$(sed -n '3,$p' "$FAKE_NSC/calls")"
}

t_mac_return_deletes_keys() {
  fake_nsc
  row_with mac-1
  mac return bc-1 -- true
  eq exit 0 "$code"
  eq stdout "bc-1: destroyed mac-1" "$out"
  has "keys removed" "rm -f ~/.ho-env" "$(sed -n 1p "$FAKE_NSC/calls")"
  eq destroy "destroy mac-1 --force" "$(sed -n 2p "$FAKE_NSC/calls")"
}

t_mac_rent() {
  # Given
  fake_nsc
  echo "$wid" > "$FAKE_NSC/3.out"
  # When
  mac rent ho-1 https://github.com/o/r main -- printf 'bc-1\thttps://cursor.com/agents/bc-1\n'
  # Then
  eq exit 0 "$code"
  eq stdout "bc-1	https://cursor.com/agents/bc-1" "$out"
  eq row "bc-1	ho-1	$wid	https://github.com/o/r	main	mac-1" "$(macs)"
}

t_mac_renew_no_row() {
  # Given: no row file
  fake_nsc
  # When
  mac renew bc-9 -- sh -c 'echo "sent ${MAC_NEW_BASE:-same}"'
  # Then
  eq exit 0 "$code"
  eq stdout "sent same" "$out"
  [ ! -f "$FAKE_NSC/calls" ] || eq "nsc calls" "" "$(cat "$FAKE_NSC/calls")"
}

t_mac_renew_alive() {
  # Given: the Mac's worker runs
  fake_nsc
  row_with mac-1
  echo alive > "$FAKE_NSC/1.out"
  # When
  mac renew bc-1 -- sh -c 'echo "sent ${MAC_NEW_BASE:-same}"'
  # Then
  eq exit 0 "$code"
  eq stdout "sent same" "$out"
  eq "nsc calls" 1 "$(wc -l < "$FAKE_NSC/calls" | tr -d ' ')"
  has "health check" "http://127.0.0.1:47199/healthz" "$(sed -n 1p "$FAKE_NSC/calls")"
  eq row "bc-1	ho-1	$wid	https://github.com/o/r	main	mac-1" "$(macs)"
}

t_mac_renew_check_fails() {
  # Given: the ssh to the Mac times out
  fake_nsc
  row_with mac-1
  echo 'ssh: connect to host mac-1 port 22: Operation timed out' > "$FAKE_NSC/1.out"
  echo 255 > "$FAKE_NSC/1.exit"
  # When
  mac renew bc-1 -- sh -c 'echo sent'
  # Then
  eq exit 1 "$code"
  eq "nsc calls" 1 "$(wc -l < "$FAKE_NSC/calls" | tr -d ' ')"
  has stderr "stop: could not check the worker on mac-1 (ssh: connect to host mac-1 port 22: Operation timed out)" "$err"
  eq row "bc-1	ho-1	$wid	https://github.com/o/r	main	mac-1" "$(macs)"
}

t_mac_renew_new_mac() {
  # Given: no Mac up
  fake_nsc
  echo "$wid" > "$FAKE_NSC/3.out"
  row_with -
  # When
  mac renew bc-1 -- sh -c 'echo "sent ${MAC_NEW_BASE:-same}"'
  # Then
  eq exit 0 "$code"
  eq stdout "sent main" "$out"
  has "same worker ID" "ho-1 $wid > ~/.cursor/agent-cli-state.json" "$(sed -n '3,$p' "$FAKE_NSC/calls")"
  eq row "bc-1	ho-1	$wid	https://github.com/o/r	main	mac-1" "$(macs)"
}

t_mac_return() {
  # Given
  fake_nsc
  row_with mac-1
  # When
  mac return bc-1 -- true
  # Then
  eq exit 0 "$code"
  eq stdout "bc-1: destroyed mac-1" "$out"
  eq row "bc-1	ho-1	$wid	https://github.com/o/r	main	-" "$(macs)"
  # When: again
  mac return bc-1 -- true
  # Then
  eq "second exit" 0 "$code"
  eq "second stdout" "bc-1: no Mac" "$out"
  eq "nsc calls" 2 "$(wc -l < "$FAKE_NSC/calls" | tr -d ' ')"
}

t_mac_return_check_fails() {
  # Given: the run check cannot read the run (exit 2)
  fake_nsc
  row_with mac-1
  # When
  mac return bc-1 -- sh -c 'echo "stop: HTTP 502 on GET /agents/bc-1/runs/run-2" >&2; exit 2'
  # Then
  eq exit 1 "$code"
  eq stdout "" "$out"
  eq stderr "stop: HTTP 502 on GET /agents/bc-1/runs/run-2
stop: could not check the run of bc-1, so mac-1 is kept" "$err"
  [ ! -f "$FAKE_NSC/calls" ] || eq "nsc calls" "" "$(cat "$FAKE_NSC/calls")"
  eq row "bc-1	ho-1	$wid	https://github.com/o/r	main	mac-1" "$(macs)"
}

t_mac_return_keeps_newer_mac() {
  # Given: the run check is where a renew names mac-2 in the row
  fake_nsc
  row_with mac-1
  printf "printf 'bc-1\\\\tho-1\\\\t%s\\\\thttps://github.com/o/r\\\\tmain\\\\tmac-2\\\\n' > \"%s\"\n" \
    "$wid" "$T/home/.config/build-in-cloud/cursor-macs.tsv" > "$T/renewed"
  # When
  mac return bc-1 -- bash "$T/renewed"
  # Then
  eq exit 0 "$code"
  eq destroy "destroy mac-1 --force" "$(sed -n 2p "$FAKE_NSC/calls")"
  eq row "bc-1	ho-1	$wid	https://github.com/o/r	main	mac-2" "$(macs)"
}

t_mac_return_keeps_row() {
  # Given: the destroy (call 2) fails
  fake_nsc
  row_with mac-1
  echo 1 > "$FAKE_NSC/2.exit"
  printf 'Failed: timeout\n' > "$FAKE_NSC/2.out"
  # When
  mac return bc-1 -- true
  # Then
  eq exit 1 "$code"
  eq stdout "" "$out"
  eq stderr "$not_given_back" "$err"
  eq row "bc-1	ho-1	$wid	https://github.com/o/r	main	mac-1" "$(macs)"
}

cases=(
  "mac rent writes the agent's row after the start command|t_mac_rent"
  "mac renew runs the command as is for an agent with no Mac|t_mac_renew_no_row"
  "mac renew sends as is while the Mac runs|t_mac_renew_alive"
  "mac renew names the new Mac after the send|t_mac_renew_new_mac"
  "mac renew rents no Mac when the worker check cannot run|t_mac_renew_check_fails"
  "mac return gives the Mac back once the run ended|t_mac_return"
  "mac return fails and keeps the Mac when the run check cannot run|t_mac_return_check_fails"
  "mac return keeps a Mac a renew named meanwhile|t_mac_return_keeps_newer_mac"
  "mac return keeps the row when the Mac is not given back|t_mac_return_keeps_row"
  "mac rent starts the worker, the keys sent by stdin|t_mac_rent_starts_worker"
  "mac renew starts the new Mac's worker under the row's worker ID|t_mac_renew_keeps_worker_id"
  "mac return deletes the keys and destroys the Mac|t_mac_return_deletes_keys"
)
