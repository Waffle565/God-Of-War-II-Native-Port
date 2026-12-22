#!/bin/bash
# gow2-rz console session 1 (handheld; the package's own clocks = max, CLOCK_ENV unset = console_hw_clk.sh's max lines):
# r1 = the exactness check GOW_GPU_MESH_RZCHK=1 (native stages drawn, each mesh draw run also checked: emulated vs native
# outputs, [gs-rzchk] in log.txt) on the fight (1b) + a negative control (1x: GOW_GPU_MESH_RZCHK_TAG=1.0000001, the RN
# tags inexact: differences must be counted) + the native stages without the check (1y, pictures); r2.. = Load on level
# cards (phase 3, LOAD_STAY 120) with the check on.
cd "$(dirname "$0")/../.."
export CONSOLE_HW="$PWD/port/comb4/console_hw_clk.sh"
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 14400 ]; do sleep 10; t=$((t + 10)); done; sleep 3; }
run() { for try in 1 2 3 4 5; do waitcon; UPD=${UPD:-update_rz1} bash port/rz/runcon.sh "$@"; grep -q "console locked\|game did not start" "port/rz/$1.log" || return 0; done; }
CHK="GOW_GPU_MESH_RZCHK=1"
run ${PFX:-r}1 "${P1:-1b 1x 1y}" "$CHK" "$CHK GOW_GPU_MESH_RZCHK_TAG=1.0000001" "GOW_GPU_MESH_NATRZ=1"
n=2; for lv in ${LEVELS:-RHOD50 BOG80 PEGA50 ATLAS220 ZEUS10 PAL80}; do
  export LOAD_STAY=120 MIG_SRC="$PWD/port/fullcheck/cards/st_$lv.ps2"; run ${PFX:-r}$n "3" "$CHK"; n=$((n + 1)); done
echo CON1_DONE
