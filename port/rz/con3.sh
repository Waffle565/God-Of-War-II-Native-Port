#!/bin/bash
# gow2-rz console session 3 (handheld, max clocks): q1 = the check on update_rz5: 1b = native vs emulated
# (GOW_GPU_MESH_RZCHK=1, header words 5 / 6 = the families with differences), 1x = the A/A control (emulated vs emulated,
# GOW_GPU_MESH_RZCHK_AA=1); then con2.sh's max-clock fps pairs (p1a: NATRZ=0 / 1, 3 rounds).
cd "$(dirname "$0")/../.."
export CONSOLE_HW="$PWD/port/comb4/console_hw_clk.sh"
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 14400 ]; do sleep 10; t=$((t + 10)); done; sleep 3; }
run() { for try in 1 2 3 4 5; do waitcon; UPD=${UPD:-update_rz5} bash port/rz/runcon.sh "$@"; grep -q "console locked\|game did not start" "port/rz/$1.log" || return 0; done; }
CHK="GOW_GPU_MESH_RZCHK=1"
run q1 "1b 1x" "$CHK" "$CHK GOW_GPU_MESH_RZCHK_AA=1"
UPD=${UPD:-update_rz5} MAXRUN=1 LOWRUN=0 TAG=a bash port/rz/con2.sh
echo CON3_DONE
