#!/bin/bash
# gpu-dk: screenshot the console every 2 min (under the lock) until the screen is no longer the fatal one (md5 prefix $1), max $2 min
G2="/c/Users/lovas/Claude/God Of War II"; cd "/c/Users/lovas/Claude/God Of War" || exit 1
source "$G2/port/hw/console_lock.sh"; end=$((SECONDS + ${2:-120} * 60))
while [ $SECONDS -lt $end ]; do
  if lock_take "$G2/port/switch/console.lock" "gpu-dk $(date '+%F %H:%M') (screen poll)" >/dev/null; then
    timeout 60 python -I "$G2/port/hw/redact_run.py" python -I tools/switch_bot.py shot "$G2/port/mile/dk2/now.jpg" >/dev/null 2>&1; ok=$?
    lock_release "$G2/port/switch/console.lock"
    m=$(md5sum "$G2/port/mile/dk2/now.jpg" | cut -c1-12)
    [ $ok = 0 ] && [ "$m" != "$1" ] && { echo "screen changed $m $(date +%T)"; exit 0; }
  fi
  sleep 120
done
echo "still fatal"; exit 1
