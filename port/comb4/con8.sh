#!/bin/bash
# gow2-comb4 console session 8: update_comb7 (= update_comb5 + native 989snd grains 23/28/29/37/40/42/43 + EMC 1600 /
# GPU mode-max clocks by default, ext gow2-comb4 e0079f4). env.txt WITHOUT clock lines (CLOCK_ENV=, the runtime's own
# clocks, [switch] mode/clocks line): c17 = Load on the RHOD50 card (LOAD_STAY 120) + 3 fights (1b); c18 = Load on the
# BOG80 card; c19 = Load on the standard hw_mig card. c20 = 2 paired rounds vs the default with the usual max-clock env.
cd "$(dirname "$0")/../.."
export CONSOLE_HW="$PWD/port/comb4/console_hw_clk.sh"
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 14400 ]; do sleep 60; t=$((t + 60)); done; }
waitcon; CLOCK_ENV= UPD=update_comb7 LOAD_STAY=120 MIG_SRC="$PWD/port/fullcheck/cards/st_RHOD50.ps2" bash port/comb4/runcon.sh c17 "3 1b 1b 1b"
sleep 30; waitcon; CLOCK_ENV= UPD=update_comb7 LOAD_STAY=120 MIG_SRC="$PWD/port/fullcheck/cards/st_BOG80.ps2" bash port/comb4/runcon.sh c18 "3"
sleep 30; waitcon; CLOCK_ENV= UPD=update_comb7 LOAD_STAY=60 bash port/comb4/runcon.sh c19 "3"
sleep 30; waitcon; UPD=update_comb7 bash port/comb4/runcon.sh c20 "1b Pb Pb 1b"
echo CON8_DONE
