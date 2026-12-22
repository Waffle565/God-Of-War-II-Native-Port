#!/bin/bash
# gow2-iopnat console session 1 (handheld, FTP, runtime default clocks: CLOCK_ENV=): update_iopnat1 (= comb7 e0079f4 +
# IRX fail-soft + grains 6 / 10 / 12-19, SMPD fn 12 / 16, ext gow2-iopnat 66f3eef). c1 = Load on RHOD50 + one fight
# (1b); c2 = Load on BOG80; c3 = Load on ZEUS10; c4 = the fail-soft test: Load on RHOD50 with SMPD 0x7958 forced to
# decline (GOW_NATIVE_SMPD_7958=0: comb3's hang) -> expected one "[IOP] IRX FAILSOFT" line and no hang.
cd "$(dirname "$0")/../.."
export CONSOLE_HW="$PWD/port/comb4/console_hw_clk.sh" CLOCK_ENV=
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 14400 ]; do sleep 60; t=$((t + 60)); done; [ ! -f port/switch/console.lock ]; }
C=$PWD/port/fullcheck/cards
waitcon && UPD=update_iopnat1 LOAD_STAY=120 MIG_SRC="$C/st_RHOD50.ps2" bash port/iopnat/runcon.sh c1 "3 1b"
sleep 30; waitcon && UPD=update_iopnat1 LOAD_STAY=120 MIG_SRC="$C/st_BOG80.ps2" bash port/iopnat/runcon.sh c2 "3"
sleep 30; waitcon && UPD=update_iopnat1 LOAD_STAY=120 MIG_SRC="$C/st_ZEUS10.ps2" bash port/iopnat/runcon.sh c3 "3"
sleep 30; waitcon && UPD=update_iopnat1 LOAD_STAY=120 MIG_SRC="$C/st_RHOD50.ps2" bash port/iopnat/runcon.sh c4 "3" "GOW_NATIVE_SMPD_7958=0"
echo CON1_DONE > port/iopnat/con1.done
