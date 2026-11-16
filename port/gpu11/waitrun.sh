#!/bin/bash
# gow2-gpu11: wait (up to MAXMIN minutes, default 180) until port/switch/console.lock is gone, then one runcon.sh
# session; retried while another agent took the lock first. usage: waitrun.sh <out name> "<phases>" [env] [env2] [env3]
G2="/c/Users/lovas/Claude/God Of War II"
LOCK="$G2/port/switch/console.lock"
end=$((SECONDS + ${MAXMIN:-180} * 60))
while [ $SECONDS -lt $end ]; do
  if [ ! -f "$LOCK" ]; then
    sleep $((RANDOM % 20 + 5))
    [ -f "$LOCK" ] && continue
    free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 10 ] && { echo "C: < 10 GB, stop"; exit 1; }
    bash "$G2/port/gpu11/runcon.sh" "$@"
    if grep -q "console locked" "$G2/port/gpu11/$1.log" 2>/dev/null; then echo "lock race, waiting again"; continue; fi
    tail -3 "$G2/port/gpu11/$1.log"
    exit 0
  fi
  sleep 30
done
echo "lock never cleared"
exit 1
