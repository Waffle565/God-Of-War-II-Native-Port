#!/bin/bash
# gow2-pgo: console fairness (coordinator 2026-12-22): waits until gow2-vu1vis (the last before us in the queue
# gow2-rz -> gow2-iop2 -> gow2-vu1vis -> gow2-pgo) has held the console lock and released it. Prints each new holder.
# "Released" = not held by gow2-vu1vis for 90 s in a row (its sessions may be several invocations with short gaps).
# Gives up after MAXH hours (default 8) without starting anything (exit 1).
L="$(cd "$(dirname "$0")/../.." && pwd)/port/switch/console.lock"
seen=""; last=""; t=0; vis=-1; max=$(( ${MAXH:-8} * 3600 ))
while [ $t -lt $max ]; do
  h=$(cut -d' ' -f1 "$L" 2>/dev/null)
  if [ -n "$h" ] && [ "$h" != "$last" ]; then echo "$(date +%T) holder $h"; seen="$seen $h"; fi
  last=$h
  [[ "$h" =~ ${QUEUE_LAST:-vis} ]] && vis=$t # (the holder token of the last agent before us; "vis" matches gow2-vu1vis)
  if [ $vis -ge 0 ] && [ $((t - vis)) -ge 90 ]; then echo "$(date +%T) QUEUE_OK"; exit 0; fi
  sleep 5; t=$((t + 5))
done
echo "QUEUE_TIMEOUT"; exit 1
