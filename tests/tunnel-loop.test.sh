#!/usr/bin/env bash
# Checks tunnel-loop.sh: a command that exits is run again after the delay, and TERM stops the loop and its child at once.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
loop=$here/tunnel-loop.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $*"; exit 1; }

TUNNEL_RETRY_SECONDS=1 bash "$loop" sh -c 'echo run; exit 3' > "$tmp/out" 2>&1 &
pid=$!
sleep 2.5
kill -TERM "$pid"
wait "$pid" 2>/dev/null
[ "$(grep -c '^run$' "$tmp/out")" -ge 2 ] || fail "command not rerun: $(cat "$tmp/out")"
grep -q '^code tunnel exited (status 3), retrying in 1 s$' "$tmp/out" || fail "no retry line: $(cat "$tmp/out")"

marker=tunnel-loop-test-$$
bash "$loop" bash -c "exec -a $marker sleep 300" &
pid=$!
sleep 0.5
start=$(date +%s)
kill -TERM "$pid"
wait "$pid"
st=$?
[ "$st" = 143 ] || fail "exit status $st, want 143"
[ $(( $(date +%s) - start )) -le 2 ] || fail "TERM took too long"
sleep 0.2
pgrep -f "$marker" >/dev/null && fail "child still running"
echo PASS
