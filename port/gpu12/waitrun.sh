#!/usr/bin/env bash
# gow2-gpu12: wait until port/switch/console.lock is gone (another agent's run), then one runcon.sh run.
# Race guard (2026-11-16: two sessions passed console_hw.sh's lock check in the same second): random 2-6 s settle, lock
# re-checked; 4 s after the start the lock must name gow2-gpu12, else this session's tree is killed before it installs.
# usage: UPD=<update> waitrun.sh <out name> "<phases>" [EXTRA_ENV] [EXTRA_ENV2] [EXTRA_ENV3]
L="/c/Users/lovas/Claude/God Of War II/port/switch/console.lock"
D="$(cd "$(dirname "$0")" && pwd)"
while :; do
  while [ -f "$L" ]; do sleep 1; done
  sleep $((2 + RANDOM % 5))
  [ -f "$L" ] && continue
  UPD=${UPD:?UPD} bash "$D/runcon.sh" "$1" "$2" "${3:-}" "${4:-}" "${5:-}" &
  P=$!
  sleep 4
  if ! grep -q "gow2-gpu12" "$L" 2>/dev/null; then
    echo "lost the lock race ($(cat "$L" 2>/dev/null)): killing session $P"
    pkill -9 -P $P 2>/dev/null; for c in $(ps -ef | awk -v p=$P '$3==p{print $2}'); do pkill -9 -P $c; kill -9 $c; done; kill -9 $P
    sleep 2; continue
  fi
  wait $P
  grep -q "^console locked" "$D/$1.log" && { echo "locked at start, retry"; continue; }
  break
done
