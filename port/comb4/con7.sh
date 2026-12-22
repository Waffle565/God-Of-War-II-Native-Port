#!/bin/bash
# gow2-comb4 console session 7: update_comb6 (= update_comb5 + native 989snd grain 37, ext gow2-comb4 6d5635c). c14 = Load
# from the main menu on the RHOD50 start card (LOAD_STAY 120) + 2 paired fight rounds vs the default; c15 = Load on the
# BOG80 card; c16 = Load on the standard hw_mig card.
cd "$(dirname "$0")/../.."
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 14400 ]; do sleep 60; t=$((t + 60)); done; }
waitcon; UPD=update_comb6 LOAD_STAY=120 MIG_SRC="$PWD/port/fullcheck/cards/st_RHOD50.ps2" bash port/comb4/runcon.sh c14 "3 1b Pb Pb 1b"
sleep 30; waitcon; UPD=update_comb6 LOAD_STAY=120 MIG_SRC="$PWD/port/fullcheck/cards/st_BOG80.ps2" bash port/comb4/runcon.sh c15 "3"
sleep 30; waitcon; UPD=update_comb6 LOAD_STAY=60 bash port/comb4/runcon.sh c16 "3"
echo CON7_DONE
