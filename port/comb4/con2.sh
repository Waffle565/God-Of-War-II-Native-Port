#!/bin/bash
# gow2-comb4 console session 2: is the RHOD50 load hang (phase 3, state 9, IOP "IRX code reached at 0x2787c") in the
# default too? c3 = update_comb3 phase 3 on the RHOD50 card, c4 = update_mip2 (no gow2-ram) phase 3 on the same card.
cd "$(dirname "$0")/../.."
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 14400 ]; do sleep 60; t=$((t + 60)); done; }
for u in "c3 update_comb3" "c4 update_mip2"; do set -- $u
  sleep 30; waitcon; UPD=$2 LOAD_STAY=60 MIG_SRC="$PWD/port/fullcheck/cards/st_RHOD50.ps2" bash port/comb4/runcon.sh $1 "3"
done
echo CON2_DONE
