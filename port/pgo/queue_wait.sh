#!/bin/bash
# gow2-pgo: console fairness (coordinator queue). Waits until the agent before us has been and gone:
#   1. until no lock holder matches QUEUE_AFTER (default "iop": gow2-iop2 / gow2-iopnat's current session);
#   2. then until a holder matching QUEUE_LAST (default "vis": gow2-vu1vis) has held the lock and not held it for 90 s
#      (its sessions may be several invocations with short gaps), or QUEUE_MAXW s (default 1800) passed with the lock
#      free and QUEUE_LAST never seen.
# Prints each new holder; QUEUE_OK and exit 0, or QUEUE_TIMEOUT after MAXH hours (default 8) and exit 1.
L="$(cd "$(dirname "$0")/../.." && pwd)/port/switch/console.lock"
last=""; t=0; rel=-1; vis=-1; max=$(( ${MAXH:-8} * 3600 ))
while [ $t -lt $max ]; do
  h=$(cut -d' ' -f1 "$L" 2>/dev/null)
  if [ -n "$h" ] && [ "$h" != "$last" ]; then echo "$(date +%T) holder $h"; fi
  last=$h
  if [ $rel -lt 0 ]; then
    [[ -n "$h" && "$h" =~ ${QUEUE_AFTER:-iop} ]] || { rel=$t; echo "$(date +%T) after-agent released"; }
  else
    [[ -n "$h" && "$h" =~ ${QUEUE_LAST:-vis} ]] && vis=$t
    if [ $vis -ge 0 ] && [ $((t - vis)) -ge ${QUEUE_GAP:-90} ]; then echo "$(date +%T) QUEUE_OK (last-agent done)"; exit 0; fi
    if [ $vis -lt 0 ] && [ $((t - rel)) -ge ${QUEUE_MAXW:-1800} ] && [ -z "$h" ]; then echo "$(date +%T) QUEUE_OK (max wait)"; exit 0; fi
  fi
  sleep 5; t=$((t + 5))
done
echo "QUEUE_TIMEOUT"; exit 1
