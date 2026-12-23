#!/bin/bash
# gow2-pgo2 console session m2 (handheld, max clocks): worker-only PGO (1b = UPD update_pgow1: PS2X_PGO=USE on
# vu/ps2_vu1_core.cpp + ps2_vif1_interpreter.cpp only, the GS thread's objects as without PGO) against update_comb7
# (1c = UPD2, the same sources without PGO), 3 paired rounds ABBAAB, then 1y = update_pgow1 under GOW_VU1PKT_KCHECK=1.
# One console_hw invocation = one lock for the whole session (~75 min). Queue (coordinator 2026-12-23, revised): comb8,
# rz2 S3, tex, then us: starts after a gow2-tex holder has come and gone (180 s free of it); 10 h timeout = not started.
cd "$(dirname "$0")/../.."
QUEUE_AFTER='^NONE$' QUEUE_LAST=${QUEUE_LAST:-tex} QUEUE_GAP=${QUEUE_GAP:-180} QUEUE_MAXW=999999 MAXH=${MAXH:-10} bash port/pgo/queue_wait.sh || { echo "QUEUE TIMEOUT: not started (wait for the coordinator)"; exit 1; }
until grep -q "^EXIT" port/pgo/build_update_pgow1.log 2>/dev/null; do sleep 30; done
grep -q "^EXIT 0" port/pgo/build_update_pgow1.log || { echo "BUILD FAILED"; exit 1; }
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 28800 ]; do sleep 5; t=$((t + 5)); done; sleep 2; }
run() { for try in 1 2 3 4 5; do waitcon; UPD=${UPD:-update_pgow1} UPD2=${UPD2:-update_comb7} bash port/pgo/runcon.sh "$@"; grep -q "console locked" "port/pgo/$1.log" || return 0; done; }
run ${OUT:-m2} "${P3:-1b 1c 1c 1b 1b 1c 1y}" "" "" "GOW_VU1PKT_KCHECK=1"
echo CON5_DONE
