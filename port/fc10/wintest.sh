#!/usr/bin/env bash
# gow2-fc10: live check of GOW_WINDOW_DISPLAY2=1 (docs/fullcheck.md "Runner windows on DISPLAY2"): under the pc lock with
# PC_LOCK_SLOTS=1 (alone), winwatch.py (hidden) watches windows / focus / GPU while two fresh runner processes start the
# way fullcheck starts them (run_port.sh): a: boot, 15 s; b: Load of cards/st_RHOD10.ps2 (menu -> level load ->
# gameplay), 80 s, captures at 62 / 70 s. Exe $FCBIN (default port/comb10/bin). Outputs port/fc10/wt/ (git-ignored).
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/comb4/shim:$PATH" PC_LOCK_SLOTS=1 PC_LOCK_MINRAM_GB=5
source port/hw/pc_lock.sh
export GOW_WINDOW_DISPLAY2=1 GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1 FCBIN="${FCBIN:-$PWD/port/comb10/bin}"
D="$PWD/port/fc10/wt"; mkdir -p "$D"
pc_lock_wait "gow2-fc10 (DISPLAY2 window test)" 14400 || { echo "lock timeout"; exit 9; }
trap pc_lock_release EXIT INT TERM
python -u port/fc10/winwatch.py "$D/winwatch.log" 135 &
W=$!; sleep 3
echo "a $(date +%T)"; bash port/fullcheck/run_port.sh "$D/a" 15 "" "" PS2X_IOP_NATIVE_STATS=1
sleep 5
echo "b $(date +%T)"; CARD_FROM="$PWD/port/fullcheck/cards/st_RHOD10.ps2" bash port/fullcheck/run_port.sh "$D/b" 80 "48:ldown,50:x,54:x" "62,70" PS2X_IOP_NATIVE_STATS=1
wait $W
grep -a "gow-window\|states\|game state" "$D/a/run.log" "$D/b/run.log" | head -12
tail -1 "$D/winwatch.log"; echo WINTEST_DONE
