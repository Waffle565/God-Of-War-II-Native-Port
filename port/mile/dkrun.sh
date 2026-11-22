#!/bin/bash
# gpu-dk2: one debug-deko3d console run (waitrun.sh), then fetch dk_debug.txt / logs (dkfetch.sh) and a screenshot of what is left
# on screen (a crash leaves "software closed because of an error" + OK: it must be dismissed before the next launch)
# usage: UPD=<update> dkrun.sh <out name> "<phases>" [env...]
G2="/c/Users/lovas/Claude/God Of War II"
bash "$G2/port/mile/waitrun.sh" "$@" > "$G2/port/mile/$1_wait.log" 2>&1; tail -6 "$G2/port/mile/$1.log"
bash "$G2/port/mile/dkfetch.sh" "$G2/port/mile/$1/fetch"
cd "/c/Users/lovas/Claude/God Of War" || exit 1
source "$G2/port/hw/console_lock.sh"
lock_take "$G2/port/switch/console.lock" "gpu-dk2 $(date '+%F %H:%M') (after-run shot)" || exit 1
timeout 60 python -I "$G2/port/hw/redact_run.py" python -I tools/switch_bot.py shot "$G2/port/mile/$1/after.jpg" >/dev/null 2>&1
lock_release "$G2/port/switch/console.lock"
echo "after.jpg $(stat -c %s "$G2/port/mile/$1/after.jpg")"
cat "$G2/port/mile/$1/fetch/dk_debug.txt" 2>/dev/null | cut -c1-400 | head -40
