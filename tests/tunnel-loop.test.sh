#!/usr/bin/env bash
# Checks tunnel-loop.sh: a command that exits is run again after the delay, and TERM stops the loop and its child at once.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
loop=$here/tunnel-loop.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $*"; exit 1; }
names() { (cd "$1" && shopt -s dotglob nullglob && echo *); }
# the stop cleanup deletes under $HOME: a fixture home, never the real one
export HOME=$tmp/home
servers=$HOME/.vscode/cli/servers
extensions=$HOME/.vscode-server/extensions
cache=$HOME/.claude/plugins/cache/market/plugin
mkdir -p "$servers"/{Stable-new,Stable-old/server,Stable-older,.locks,.old/Stable-killed} "$extensions"/{a.b-1.0.0,a.b-1.1.0,c.d-2.0.0} "$cache"/{1.0.0,1.1.0} "$tmp/outside"
echo '["Stable-new","Stable-old","Stable-gone"]' > "$servers/lru.json"
echo '{"a.b-1.0.0":true,"c.d-2.0.0":false,"../../../outside":true}' > "$extensions/.obsolete"
touch "$cache/1.0.0/.orphaned_at"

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

# the TERM above ran the stop cleanup on the fixture home
[ "$(names "$servers")" = ".locks Stable-new lru.json" ] || fail "server versions left: $(names "$servers")"
[ "$(names "$extensions")" = ".obsolete a.b-1.1.0 c.d-2.0.0" ] || fail "extensions left: $(names "$extensions")"
[ -d "$tmp/outside" ] || fail "an .obsolete name with a path deleted outside the extensions folder"
[ "$(names "$cache")" = "1.1.0" ] || fail "plugin versions left: $(names "$cache")"

# without lru.json, or when its first version is not on disk, nothing says which server is in use: every version stays
mkdir "$servers/Stable-other"
for lru in '' '["Stable-gone","Stable-new"]'; do
  if [ -n "$lru" ]; then echo "$lru" > "$servers/lru.json"; else rm "$servers/lru.json"; fi
  bash "$loop" sleep 300 &
  pid=$!
  sleep 0.5
  kill -TERM "$pid"
  wait "$pid"
  [ -d "$servers/Stable-new" ] && [ -d "$servers/Stable-other" ] || fail "versions deleted with lru.json '$lru': $(names "$servers")"
done
echo PASS
