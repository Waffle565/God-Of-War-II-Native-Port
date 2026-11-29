#!/bin/bash
# gow2-ram: wait (up to 4 h) until port/switch/console.lock is free, then port/ram/runcon.sh "$@" (console_hw.sh takes
# the lock atomically itself; if another agent wins the race it exits at once ("held by") and this retries).
G2="/c/Users/lovas/Claude/God Of War II"
t0=$(date +%s)
while :; do
  [ $(( $(date +%s) - t0 )) -gt 14400 ] && { echo "CONWAIT_TIMEOUT"; exit 9; }
  if [ ! -e "$G2/port/switch/console.lock" ]; then
    bash "$G2/port/ram/runcon.sh" "$@"
    if grep -q "console locked:" "$G2/port/ram/$1.log" 2>/dev/null && ! grep -q "ACCEPT" "$G2/port/ram/$1.log"; then sleep 60; continue; fi
    echo "CONWAIT_DONE"; exit 0
  fi
  sleep 30
done
