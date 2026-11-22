#!/bin/bash
# gpu-mile3 (copy of port/gpu25/waitrun.sh): wait (up to MAXMIN minutes, default 180) for the console lock, then one runcon.sh session; the lock itself
# is taken atomically inside console_hw.sh (port/hw/console_lock.sh): on "console locked" wait and retry.
# usage: UPD=<update> waitrun.sh <out name> "<phases>" [env] [env2] [env3]
G2="/c/Users/lovas/Claude/God Of War II"
LOCK="$G2/port/switch/console.lock"
end=$((SECONDS + ${MAXMIN:-180} * 60))
while [ $SECONDS -lt $end ]; do
  if [ ! -f "$LOCK" ]; then
    free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 10 ] && { echo "C: < 10 GB, stop"; exit 1; }
    bash "$G2/port/mile/runcon.sh" "$@"
    if grep -q "console locked" "$G2/port/mile/$1.log" 2>/dev/null; then echo "lock race, waiting again"; sleep 20; continue; fi
    tail -3 "$G2/port/mile/$1.log"
    exit 0
  fi
  sleep 10
done
echo "lock never cleared"
exit 1
