#!/usr/bin/env bash
# gow2-iopn42: wait until port/switch/console.lock is gone (another agent's session), then one runcon.sh run; console_hw.sh
# takes the lock itself (atomic, port/hw/console_lock.sh): when it reports "console locked", wait and retry (max 3 h).
# usage: UPD=<update> waitrun.sh <out name> "<phases>" [EXTRA_ENV]
L="/c/Users/lovas/Claude/God Of War II/port/switch/console.lock"
end=$(( $(date +%s) + 10800 ))
while :; do
  while [ -f "$L" ]; do [ $(date +%s) -ge $end ] && { echo "WAIT_TIMEOUT"; exit 1; }; sleep 5; done
  UPD=${UPD:?UPD} bash "$(dirname "$0")/runcon.sh" "$1" "$2" "${3:-}"
  grep -q "console locked" "$(dirname "$0")/$1.log" || break
  echo "lock taken by another session, retrying"; sleep 10
done
echo "RUN_DONE $1"
