#!/usr/bin/env bash
# Runs the given command (code tunnel) again 30 s after every exit, so a tunnel that cannot start (login code expired, the account's 10-tunnel limit) never stops the container and /status keeps answering. The entrypoint execs into this script rather than looping itself: the dashboard reads a still-running entrypoint.sh as "setup not done yet".
set -u
delay=${TUNNEL_RETRY_SECONDS:-30}
pid=
# a foreground child would hold the trap until it exits, so the child and the sleep run in the background and wait is interrupted by the signal
# On every stop (so on a restart too) the home volume loses what nothing uses any more. Biggest first: Docker kills the container 10 s after TERM, and whatever is left goes on the next stop.
cleanup() {
  local servers=$HOME/.vscode/cli/servers extensions=$HOME/.vscode-server/extensions keep d f
  # VS Code server versions (about 500 MB each, the CLI keeps 5): only the one used last stays, the first name in the CLI's lru.json. A client on another version downloads its server again.
  keep=$(jq -r '.[0] // empty' "$servers/lru.json" 2>/dev/null)
  if [ -n "$keep" ] && [ -d "$servers/$keep" ] && mkdir -p "$servers/.old"; then
    # moved aside first: the CLI takes any folder with a version's name for a complete server, also one a kill left half deleted
    for d in "$servers"/*/; do [ "$d" = "$servers/$keep/" ] || mv "$d" "$servers/.old/"; done
    rm -rf "$servers/.old"
  fi
  # extension versions an update or an uninstall replaced: the server lists their folders in .obsolete and deletes them only at its next start
  jq -r 'to_entries[] | select(.value == true and (.key | test("^[^./][^/]*$"))) | .key' "$extensions/.obsolete" 2>/dev/null | while IFS= read -r d; do rm -rf "${extensions:?}/$d"; done
  # Claude Code plugin versions an update replaced: Claude Code marks them with .orphaned_at and keeps them 7 more days for sessions still running, and a stop ends those
  for f in "$HOME"/.claude/plugins/cache/*/*/*/.orphaned_at; do [ -f "$f" ] && rm -rf "${f%/*}"; done
}
stop() {
  [ -n "$pid" ] && kill -TERM "$pid" 2>/dev/null
  cleanup
  exit "$1"
}
trap 'stop 143' TERM
trap 'stop 130' INT
while :; do
  "$@" &
  pid=$!
  wait "$pid"
  st=$?
  echo "code tunnel exited (status $st), retrying in $delay s" >&2
  sleep "$delay" &
  pid=$!
  wait "$pid"
done
