#!/bin/bash
# gow2-comb4 console session 4: update_comb5 (= update_comb4 + native SMPD 0x7958, ext gow2-comb4 608fd31). c8 = Load
# from the main menu on the RHOD50 start card (phase 3, LOAD_STAY 120: opening scene / Zeus Blade) + 3 paired fight
# rounds vs the default; c9 = Load on the BOG80 card (light shaft); c10 = Load on the standard hw_mig card.
cd "$(dirname "$0")/../.."
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 14400 ]; do sleep 60; t=$((t + 60)); done; }
waitcon; UPD=update_comb5 LOAD_STAY=120 MIG_SRC="$PWD/port/fullcheck/cards/st_RHOD50.ps2" bash port/comb4/runcon.sh c8 "3 1b Pb Pb 1b 1b Pb"
sleep 30; waitcon; UPD=update_comb5 LOAD_STAY=120 MIG_SRC="$PWD/port/fullcheck/cards/st_BOG80.ps2" bash port/comb4/runcon.sh c9 "3"
sleep 30; waitcon; UPD=update_comb5 LOAD_STAY=60 bash port/comb4/runcon.sh c10 "3"
echo CON4_DONE
