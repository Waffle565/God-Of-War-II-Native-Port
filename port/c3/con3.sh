#!/bin/bash
# gow2-c3 console session 3 (handheld, the shipped rates GOW_EMC_MHZ=0 GOW_GPU_MHZ=0): c4 = update_c3c 1b (#4a only; #4b looked slower in c1 + c3) vs
# Pb, two more pairs (c2 had one: 38.4 vs 35.9). Starts after con2.sh; waits for a free console lock.
cd "$(dirname "$0")/../.."
until grep -q CON2_DONE port/c3/con2.out; do sleep 30; done
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 14400 ]; do sleep 60; t=$((t + 60)); done; sleep 30; }
run() { for try in 1 2 3 4 5; do waitcon; UPD=${UPD:-update_c3c} bash port/c3/runcon.sh "$@"; grep -q "console locked" "port/c3/$1.log" || return 0; done; }
SH="GOW_EMC_MHZ=0 GOW_GPU_MHZ=0"
run c4 "${P4:-Pb 1b 1b Pb}" "$SH GOW_GS_SETUP_STAGE=1" "$SH GOW_GS_SETUP_STAGE=1 GOW_GS_SETLAST_STAGE=1"
echo CON3_DONE
