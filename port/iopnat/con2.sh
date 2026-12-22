#!/bin/bash
# gow2-iopnat console session 2 (handheld, FTP, runtime default clocks): update_iopnat2 (ext dd78ee5 = iopnat1 + SMPD fn
# 18 / 1b, 989snd #27 / #28 block path, grain 7 fn 00 / 20 outside the tick, stream missing-file tails, 0x230 fast path).
# d1 = Load RHOD50 + one fight (1b); d2 = Load ZEUS10; d3 = New Game + intro movie (M: the movie / audio streams).
# Pass: LOADCHK ok, irx_reached=0, failsoft=0, ACCEPT ok, readback md5 = the default.
cd "$(dirname "$0")/../.."
export CONSOLE_HW="$PWD/port/comb4/console_hw_clk.sh" CLOCK_ENV=
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 14400 ]; do sleep 5; t=$((t + 5)); done; [ ! -f port/switch/console.lock ]; }
C=$PWD/port/fullcheck/cards
# one run, again while another session took the lock between waitcon and console_hw's atomic lock_take
run() { local n=$1 i; for i in $(seq 1 60); do waitcon || return 1; bash port/iopnat/runcon.sh "$@"; grep -q "^console locked" "port/iopnat/$n.log" || return 0; sleep 5; done; }
UPD=update_iopnat2 LOAD_STAY=120 MIG_SRC="$C/st_RHOD50.ps2" run d1 "3 1b"
sleep 20; UPD=update_iopnat2 LOAD_STAY=120 MIG_SRC="$C/st_ZEUS10.ps2" run d2 "3"
sleep 20; UPD=update_iopnat2 run d3 "M"
echo CON2_DONE > port/iopnat/con2.done
