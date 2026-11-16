#!/usr/bin/env bash
# gow2-gpu12: wait until port/switch/console.lock is gone (another agent's run), then one runcon.sh run; retried when
# console_hw.sh's atomic lock_take (port/hw/console_lock.sh) finds the lock taken in between.
# usage: UPD=<update> waitrun.sh <out name> "<phases>" [EXTRA_ENV] [EXTRA_ENV2] [EXTRA_ENV3]
L="/c/Users/lovas/Claude/God Of War II/port/switch/console.lock"
D="$(cd "$(dirname "$0")" && pwd)"
while :; do
  while [ -f "$L" ]; do sleep 2; done
  UPD=${UPD:?UPD} bash "$D/runcon.sh" "$1" "$2" "${3:-}" "${4:-}" "${5:-}"
  grep -q "^console locked" "$D/$1.log" || break
  echo "lock taken at start ($(head -1 "$D/$1.log")), waiting again"
done
