#!/bin/bash
# gow2-comb4 console session 3: bisect the Load hang (phase 3 = boot, Load slot 1 -> state 9, IOP "IRX code reached at
# 989snd+0x177c", no flips) over the kept packages, standard hw_mig card: c5 update_sh24, c6 update_sh20, c7 update_gpu25b.
cd "$(dirname "$0")/../.."
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 14400 ]; do sleep 60; t=$((t + 60)); done; }
for u in "c5 update_sh24" "c6 update_sh20" "c7 update_gpu25b"; do set -- $u
  sleep 30; waitcon; UPD=$2 LOAD_STAY=30 bash port/comb4/runcon.sh $1 "3"
done
echo CON3_DONE
