#!/usr/bin/env bash
# Runs the given command (code tunnel) again 30 s after every exit, so a tunnel that cannot start (login code expired, the account's 10-tunnel limit) never stops the container and /status keeps answering. The entrypoint execs into this script rather than looping itself: the dashboard reads a still-running entrypoint.sh as "setup not done yet".
set -u
delay=${TUNNEL_RETRY_SECONDS:-30}
pid=
# a foreground child would hold the trap until it exits, so the child and the sleep run in the background and wait is interrupted by the signal
trap '[ -n "$pid" ] && kill -TERM "$pid" 2>/dev/null; exit 143' TERM
trap '[ -n "$pid" ] && kill -TERM "$pid" 2>/dev/null; exit 130' INT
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
