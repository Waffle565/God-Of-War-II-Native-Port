#!/bin/bash
# gow2-vu1vis console session 1: update_vis1 (ext gow2-vu1vis: [vu1-decl] + decline details, PS2X_ORACLES=OFF), handheld,
# runtime clocks (CLOCK_ENV=). c1 = Load on the ATLAS235 start card (PC fullcheck: kind 1 reason 30 declines there) with
# GOW_VU1PKT_DECLDUMP=1 (the micro program dumped at the first decline), LOAD_STAY 120, then the 1b fight (ACCEPT);
# c2 (right after, same turn) = Load on the rhodes base card + GOW_WARP=PEGA35 (the other declining level of the PC suite).
# Queue (coordinator 2026-12-22): gow2-rz, gow2-iop2 (its lock reads gow2-iopnat), then this; the lock is taken only after gow2-iop2 released it.
cd "$(dirname "$0")/../.."
L=port/switch/console.lock
seen=0; t=0
while [ $t -lt 43200 ]; do
  c=$(cat $L 2>/dev/null)
  case "$c" in *gow2-iop2*|*gow2-iopnat*) seen=1 ;; esac
  # free after iop2: 20 s of grace for iop2's own next session (a retake keeps the loop waiting), then ours
  if [ $seen = 1 ] && [ -z "$c" ]; then sleep 20; [ -f $L ] || break; fi
  sleep 2; t=$((t + 2))
done
echo "iop2 done (seen=$seen) $(date +%T)"
export CONSOLE_HW="$PWD/port/comb4/console_hw_clk.sh"
CLOCK_ENV= UPD=update_vis1 LOAD_STAY=120 MIG_SRC="$PWD/port/fullcheck/cards/st_ATLAS235.ps2" bash port/vu1vis/runcon.sh c1 "3 1b" "GOW_VU1PKT_DECLDUMP=1"
CLOCK_ENV= UPD=update_vis1 LOAD_STAY=150 MIG_SRC="$PWD/port/pcsx2cmp/cards/rhodes.ps2" bash port/vu1vis/runcon.sh c2 "3" "GOW_VU1PKT_DECLDUMP=1 GOW_WARP=PEGA35"
echo CON1_DONE $(date +%T)
