#!/bin/bash
# gow2-vu1vis console turn 1 (one lock turn, coordinator 2026-12-22: take the next free slot, hold it for the whole turn):
# update_vis1 (ext gow2-vu1vis: [vu1-decl] + decline details, PS2X_ORACLES=OFF), handheld, runtime clocks (CLOCK_ENV=).
# Phases (port/vu1vis/console_vis.sh): 3 = Load on the ATLAS235 start card (PC fullcheck: kind 1 reason 30 declines) with
# GOW_VU1PKT_DECLDUMP=1, LOAD_STAY 120; 4 = Load on the rhodes base card + GOW_WARP=PEGA35 (the other declining level);
# 1b = the pad-script save + fight (ACCEPT, fps).
cd "$(dirname "$0")/../.."
t=0; while [ -f port/switch/console.lock ] && [ $t -lt 43200 ]; do sleep 2; t=$((t + 2)); done
export CONSOLE_HW="$PWD/port/vu1vis/console_vis.sh"
CLOCK_ENV= UPD=update_vis1 LOAD_STAY=150 MIG_SRC="$PWD/port/fullcheck/cards/st_ATLAS235.ps2" MIG2_SRC="$PWD/port/pcsx2cmp/cards/rhodes.ps2" \
  bash port/vu1vis/runcon.sh c1 "3 4 1b" "GOW_VU1PKT_DECLDUMP=1" "GOW_VU1PKT_DECLDUMP=1 GOW_WARP=PEGA35"
echo CON1_DONE $(date +%T)
