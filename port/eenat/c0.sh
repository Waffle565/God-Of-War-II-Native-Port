#!/usr/bin/env bash
# eenat-L00 (2026-12-24): C0, the one PC capture run (docs/ee-native-plan.md L00, port/eenat/INTERFACE.md s. 6).
# Exe port/eenat/bin_cap (pcbuild.sh with GEN_ALL_ARGS=--capture-all: every lots.csv function wrapped) copied to
# port/fullcheck/bin_eenat; one run_port.sh run from the start card of CMBT11 (a combat arena, fullcheck PASS on comb8):
# title -> Load -> slot (menu code; X again at 58 / 62 / 66 s: the first capture run's load screen came up after the
# 54 s X, port/eenat/c0menurun), then fullcheck's FIGHT pad pattern from 96 s to the end (fight + gameplay).
# Handshake with the comb10 suite (coordinator 2026-12-24): pc_lock (PC_LOCK_SLOTS=1, the suite's setting) is taken
# only between game runs; then port/fc10/pause.ps1 (if suite processes exist), check that no bin_fc10 runner is alive,
# the run, port/fc10/resume.ps1. Stop rules: no start while larp.exe runs; larp.exe during the run kills the run
# (CAPTURE_ABORTED_LARP; rerun later). RAM >= 6 GB (run_port.sh), BelowNormal (nice 19), audio off, DISPLAY2 window.
# Output: port/eenat/cap/c0.bin (git-ignored; size note in port/eenat/cap.md), run dir port/eenat/c0run.
set -u
cd "$(dirname "$0")/../.."
O=port/eenat; R=$PWD/$O/c0run; CAP=$PWD/$O/cap/c0.bin; SECS=${C0_SECS:-300}
mkdir -p $O/cap port/fullcheck/bin_eenat
cp $O/bin_cap/ps2EntryRunner.exe port/fullcheck/bin_eenat/
larp() { powershell -NoProfile -c "@(Get-Process -Name larp -ErrorAction SilentlyContinue).Count" 2>/dev/null | tr -dc '0-9'; }
while [ "$(larp)" != 0 ]; do echo "$(date +%T) larp.exe running, waiting"; sleep 60; done
CARD=$(python -I -c "import sys; sys.path.insert(0, 'port/fullcheck'); import fullcheck as fc; print(fc.card_for('CMBT11'))")
G=$(python -I -c "
import sys; sys.path.insert(0, 'port/fullcheck'); import fullcheck as fc
f = ','.join('%d:%s' % (t, ('square*0.2' if (t // 2) % 4 else 'triangle*0.4') if t % 2 == 0 else ('lup*0.8' if t % 6 == 1 else 'square*0.2')) for t in range(96, $SECS - 10))
print(fc.LOAD + ',58:x,62:x,66:x,' + f)")
export PC_LOCK_SLOTS=1 PC_LOCK_MINRAM_GB=6
export GOW_CD_NATIVE=1 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1 GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1
source port/hw/pc_lock.sh
pc_lock_wait "eenat-L00 (C0 capture)" 14400 || { echo C0_LOCK_TIMEOUT; exit 1; }
paused=0
trap 'pc_lock_release; [ $paused = 1 ] && powershell -NoProfile -File port/fc10/resume.ps1' EXIT
if powershell -NoProfile -File port/fc10/pause.ps1; then paused=1; fi
n=$(powershell -NoProfile -c "@(Get-CimInstance Win32_Process | Where-Object { \$_.ExecutablePath -like '*\port\fullcheck\bin_fc10\ps2EntryRunner.exe' }).Count" | tr -dc '0-9')
[ "$n" != 0 ] && { echo "C0_ABORT: $n fc10 runner(s) alive"; exit 1; }
rm -f "$CAP"
( while sleep 10; do [ -f "$R.done" ] && exit 0; if [ "$(larp)" != 0 ]; then echo "$(date +%T) larp.exe: killing the capture run"; touch "$R.larp"
    powershell -NoProfile -c "Get-CimInstance Win32_Process | Where-Object { \$_.ExecutablePath -like '*\port\fullcheck\bin_eenat\ps2EntryRunner.exe' } | ForEach-Object { taskkill /PID \$_.ProcessId /T /F }" >/dev/null 2>&1; exit 0; fi; done ) &
rm -f "$R.done" "$R.larp"
t0=$(date +%s)
CARD_FROM="$CARD" FCBIN="$PWD/port/fullcheck/bin_eenat" nice -n 19 bash port/fullcheck/run_port.sh "$R" "$SECS" "$G" "80,120,160,200,240,280" \
  GOW_EENAT_CAPTURE="$(cygpath -w "$CAP")" PS2X_IOP_NATIVE_STATS=1
touch "$R.done"
echo "run $(( $(date +%s) - t0 )) s; $(cat "$R/exit.txt" 2>/dev/null)"
[ -f "$R.larp" ] && { echo CAPTURE_ABORTED_LARP; exit 1; }
grep -E "^\[eenat\]|^\[ee-native\] GOW|game state" "$R/run.log" | tail -8
ls -l "$CAP"
echo C0_DONE
