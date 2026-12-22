#!/bin/bash
# gow2-pgo console session 2 (handheld, max clocks): the particle census flags (ext gow2-ppart, package update_ppart2,
# non-PGO) checked on the console with the typed kernels' oracle: k1 = 1b GOW_VU1PKT_KCHECK=1 + both flags (every
# particle run also on the register-file oracle, memory / packets / Carry compared: "[vu1pkt-k] part differs" lines),
# 1x = KCHECK alone (the baseline's count), 1y = both flags without KCHECK (pictures, [vu1pkt-part-memo] counters).
# Starts after con1.sh; waits for a free console lock.
cd "$(dirname "$0")/../.."
[ "${WAIT_CON1:-1}" = 1 ] && until grep -q CON1_DONE port/pgo/con1.out 2>/dev/null; do sleep 30; done
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 14400 ]; do sleep 60; t=$((t + 60)); done; sleep 20; }
run() { for try in 1 2 3 4 5; do waitcon; UPD=${UPD:-update_ppart2} bash port/pgo/runcon.sh "$@"; grep -q "console locked" "port/pgo/$1.log" || return 0; done; }
F="GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1"
run k1 "1b 1x 1y" "GOW_VU1PKT_KCHECK=1 $F" "GOW_VU1PKT_KCHECK=1" "$F"
echo CON2_DONE
