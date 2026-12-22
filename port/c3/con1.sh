#!/bin/bash
# gow2-c3 console session 1 (handheld), package update_c3c (both flags, off by default), vs the CURRENT_DEFAULT (Pb):
# c1 at max EMC / GPU (console_hw's env.txt): M + 3 rounds of 1b = step 1 (GOW_GS_SETUP_STAGE=1), 1x = step 1 + 2
# (+ GOW_GS_SETLAST_STAGE=1), Pb; c2 = one pair at the shipped rates (GOW_EMC_MHZ=0 GOW_GPU_MHZ=0): 1x vs Pb.
# Waits for a free console lock (another agent's session first); retries when another session took it first.
cd "$(dirname "$0")/../.."
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 14400 ]; do sleep 60; t=$((t + 60)); done; sleep 30; }
run() { for try in 1 2 3 4 5; do waitcon; UPD=${UPD:-update_c3c} bash port/c3/runcon.sh "$@"; grep -q "console locked" "port/c3/$1.log" || return 0; done; }
S1="GOW_GS_SETUP_STAGE=1"; S2="GOW_GS_SETUP_STAGE=1 GOW_GS_SETLAST_STAGE=1"; SH="GOW_EMC_MHZ=0 GOW_GPU_MHZ=0"
run c1 "${P1:-M 1b 1x Pb Pb 1x 1b 1b 1x Pb}" "$S1" "$S2"
[ "${SHIPPED:-1}" = 1 ] && run c2 "${P2:-1x Pb}" "$SH $S1" "$SH $S2"
echo CON1_DONE
