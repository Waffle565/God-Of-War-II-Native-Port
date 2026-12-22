#!/bin/bash
# gow2-vu1vis console turn 2 (one lock turn, ~15 min): update_vis2 (ext c212cd6: + native 679e9ed6) on the ATLAS235 start card,
# LOAD_STAY 150, GOW_VU1PKT_DECLDUMP=8 (any decline left dumps code + data for decl2rec.py). Expect [vu1-decl] declined 0.
# Waits for a free lock (coordinator's queue: run when told to take the next free slot).
cd "$(dirname "$0")/../.."
t=0; while [ -f port/switch/console.lock ] && [ $t -lt 43200 ]; do sleep 2; t=$((t + 2)); done
export CONSOLE_HW="$PWD/port/vu1vis/console_vis.sh"
CLOCK_ENV= UPD=update_vis2 LOAD_STAY=150 MIG_SRC="$PWD/port/fullcheck/cards/st_ATLAS235.ps2" \
  bash port/vu1vis/runcon.sh c2 "3" "GOW_VU1PKT_DECLDUMP=8"
echo CON2_DONE $(date +%T)
