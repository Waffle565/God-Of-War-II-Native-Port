#!/usr/bin/env bash
# gow2-trim2: port/trim/pcq.sh one unit at a time (step 1 per gapseq stage 1 3 6 2 5 m, then step 2), the user's game first
# (coordinator 2026-12-23): before each unit wait until larp.exe has been gone 5 min; while a unit runs, if larp.exe
# appears, stop the unit's whole process tree (a frozen run breaks its timing) and redo the unit after the 5 min.
# port/trim/pcq.hold.ext (a coordinator hold): no unit starts while it exists. s6r = stage 6 again. NOTBEFORE=<epoch s>: no unit starts before then (coordinator pauses). lowprio.ps1 keeps the trim runners at low priority. Outputs port/trim/pcqu/<unit>.out, log port/trim/pcqsup.out.
cd "$(dirname "$0")/../.."
larp() { [ "$(cat port/trim/larp.state 2>/dev/null)" = 1 ]; }  # written by larpwatch.ps1 (no spawn per poll)
waitfree() { local g=0; while [ $g -lt 300 ] || [ "$(date +%s)" -lt "${NOTBEFORE:-0}" ] || [ -f port/trim/pcq.hold.ext ]; do if larp || [ "$(cat port/trim/larp.state.ram 2>/dev/null || echo 99)" -lt 8 ]; then g=0; [ -f port/trim/pcq.hold ] || { touch port/trim/pcq.hold; echo "$(date +%T) larp running: hold"; }; else g=$((g+10)); fi; sleep 10; done; [ -f port/trim/pcq.hold.ext ] || rm -f port/trim/pcq.hold; }
killtree() { # Windows-side tree kill of the unit's bash (MSYS pid -> WINPID)
  local w; w=$(ps -p "$1" 2>/dev/null | awk 'NR==2 {print $4}'); [ -n "$w" ] && taskkill //F //T //PID "$w" >/dev/null 2>&1
  powershell -NoProfile -Command 'Get-Process ps2EntryRunner -EA SilentlyContinue | ? { $_.Path -like "*trim*" } | Stop-Process -Force' 2>/dev/null
  rm -f port/hw/pc_run.lock; }
M=port/trim/lowprio.on; touch $M
echo 0 > port/trim/larp.state
powershell -NoProfile -WindowStyle Hidden -File port/trim/larpwatch.ps1 -Root "$(cygpath -m "$PWD")" > /dev/null 2>&1 &
powershell -NoProfile -WindowStyle Hidden -File port/trim/lowprio.ps1 -Marker "$(cygpath -m "$PWD/$M")" -PeakLog "" > /dev/null 2>&1 &
for u in ${UNITS:-s1 s3 s6 s2 s5 sm l2 s6r}; do
  [ -f port/trim/pcqu/$u.done ] && continue
  while :; do
    waitfree
    echo "$(date +%T) unit $u start"
    case $u in s*) ONLY=1 STAGES=$(echo ${u#s} | tr -d r) GAP_MAX=5 bash port/trim/pcq.sh > port/trim/pcqu/$u.sh.out 2>&1 & ;; l2) ONLY=2 bash port/trim/pcq.sh > port/trim/pcqu/$u.sh.out 2>&1 & ;; esac
    pid=$!; hit=0
    while kill -0 $pid 2>/dev/null; do if larp; then hit=1; touch port/trim/pcq.hold; killtree $pid; echo "$(date +%T) larp: unit $u stopped, redo"; break; fi; sleep 3; done
    wait $pid 2>/dev/null
    [ $hit = 1 ] && continue
    case $u in s*) cp port/trim/pcq_1.out port/trim/pcqu/$u.out;; l2) cp port/trim/pcq_2.out port/trim/pcqu/$u.out;; esac
    touch port/trim/pcqu/$u.done; echo "$(date +%T) unit $u done"; break
  done
done
rm -f $M; echo PCQSUP_DONE
