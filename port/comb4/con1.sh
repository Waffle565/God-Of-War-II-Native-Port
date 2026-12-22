#!/bin/bash
# gow2-comb4 console session 1: c1 = 3 paired fight rounds update_comb4 vs the default (1b Pb Pb 1b 1b Pb) + phase 3 on
# the RHOD50 start card (LOAD_STAY 120: opening scene / Zeus Blade start), then c2 = phase 3 on the BOG80 start card
# (the temple light shaft = mipmapped mesh batches on the deko3d path). Each waits for the console lock first.
cd "$(dirname "$0")/../.."
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 14400 ]; do sleep 60; t=$((t + 60)); done; }
waitcon; UPD=update_comb4 LOAD_STAY=120 MIG_SRC="$PWD/port/fullcheck/cards/st_RHOD50.ps2" bash port/comb4/runcon.sh c1 "1b Pb Pb 1b 1b Pb 3"
sleep 30; waitcon; UPD=update_comb4 LOAD_STAY=120 MIG_SRC="$PWD/port/fullcheck/cards/st_BOG80.ps2" bash port/comb4/runcon.sh c2 "3"
echo CON1_DONE
