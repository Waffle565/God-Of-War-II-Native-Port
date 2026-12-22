#!/bin/bash
# gow2-vu1vis console session 1: update_vis1 (ext gow2-vu1vis: [vu1-decl] + decline details, PS2X_ORACLES=OFF), handheld,
# runtime clocks (CLOCK_ENV=). c1 = Load on the ATLAS235 start card (PC fullcheck: kind 1 reason 30 declines there) with
# GOW_VU1PKT_DECLDUMP=1 (the micro program dumped at the first decline), LOAD_STAY 120, then the 1b fight (ACCEPT);
# c2 = Load on the rhodes base card + GOW_WARP=PEGA35 (the other declining level of the PC suite).
cd "$(dirname "$0")/../.."
export CONSOLE_HW="$PWD/port/comb4/console_hw_clk.sh"
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 14400 ]; do sleep 60; t=$((t + 60)); done; }
waitcon; CLOCK_ENV= UPD=update_vis1 LOAD_STAY=120 MIG_SRC="$PWD/port/fullcheck/cards/st_ATLAS235.ps2" bash port/vu1vis/runcon.sh c1 "3 1b" "GOW_VU1PKT_DECLDUMP=1"
sleep 30; waitcon; CLOCK_ENV= UPD=update_vis1 LOAD_STAY=150 MIG_SRC="$PWD/port/pcsx2cmp/cards/rhodes.ps2" bash port/vu1vis/runcon.sh c2 "3" "GOW_VU1PKT_DECLDUMP=1 GOW_WARP=PEGA35"
echo CON1_DONE
