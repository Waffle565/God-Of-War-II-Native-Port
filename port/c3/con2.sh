#!/bin/bash
# gow2-c3 console session 2 (tie-break, handheld, max EMC / GPU): c3 = update_c3c 1b (step 1) / 1x (step 1 + 2) vs Pb,
# two more rounds each. Starts after con1.sh's sessions; waits for a free console lock.
cd "$(dirname "$0")/../.."
until grep -q CON1_DONE port/c3/con1.out; do sleep 30; done
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 14400 ]; do sleep 60; t=$((t + 60)); done; sleep 30; }
run() { for try in 1 2 3 4 5; do waitcon; UPD=${UPD:-update_c3c} bash port/c3/runcon.sh "$@"; grep -q "console locked" "port/c3/$1.log" || return 0; done; }
run c3 "${P3:-Pb 1b 1x 1x 1b Pb}" "GOW_GS_SETUP_STAGE=1" "GOW_GS_SETUP_STAGE=1 GOW_GS_SETLAST_STAGE=1"
echo CON2_DONE
