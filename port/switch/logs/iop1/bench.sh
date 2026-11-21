#!/bin/bash
# Task 1 A/B (agent gow2-gpu4): IOP inline (A) vs IopRun thread on core 3 (B), installed update_ee2, fight runs.
# Run from the GoW1 repo root. Restores on exit: deletes test env.txt + gow2.pnach, console to home menu.
set -u
R="/c/Users/lovas/Claude/God Of War II/port/switch/logs/iop1"
G2="/c/Users/lovas/Claude/God Of War II/tools/switch/g2run.sh"
source tools/switch_lib.sh
restore() {
  trap - EXIT INT TERM
  sw_transfer >/dev/null
  t=$(B title); [ "$t" = 0100D0D0600C0000 ] && { GAME_TID=0100D0D0600C0000; sw_home_close "$R"; }
  F rm switch/gow2/env.txt >/dev/null 2>&1; F rm switch/gow2/gow2.pnach >/dev/null 2>&1
  F ls switch/gow2 > "$R/final_ls.txt" 2>&1
  echo "restored"
}
trap restore EXIT INT TERM
sw_transfer
F put "$R/gow2.pnach" switch/gow2 >/dev/null || { echo "pnach put failed"; exit 1; }
for run in ${RUNS:-A1 B1 A2 B2}; do
  side=${run:0:1}
  echo "== $run $(date +%T)"
  bash "$G2" "$R/$run" "$R/env$side/env.txt" 75 300
done
