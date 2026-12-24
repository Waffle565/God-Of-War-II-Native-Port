#!/usr/bin/env bash
# gow2-fc10 (coordinator 2026-12-24): after gow2-trim2's queue (gate.ps1 reports only "hold.req" on two checks 5 min
# apart: trim done, no build / disk job, no larp.exe, free RAM >= 8 GB), ONE live PCSX2 window check alone under the pc
# lock (PC_LOCK_SLOTS=1): winwatch.py (hidden, 75 s) + `pcsx2drv.py 25` (boot 25 s + one F8 shot) with
# GOW_WINDOW_DISPLAY2=1. PASS = 0 foreground changes, 0 windows outside DISPLAY2, 0 consoles, a fresh shot -> hold.req
# removed (gate.sh starts the suite with PCSX2). FAIL -> nop2.req (items needing a new PCSX2 reference = UNCHECKED, queued
# in unchecked.txt) and hold.req removed. Log port/fc10/after_trim.out (P2TEST_PASS / P2TEST_FAIL, HOLD_REMOVED).
cd "$(dirname "$0")/../.."
O=port/fc10; L=$O/after_trim.out; G="$(cygpath -w "$PWD/$O/gate.ps1")"
log() { echo "$(date '+%F %T') $*" >> $L; }
t0=$(date +%s); ok=0; last=""
while :; do
  s=$(powershell -NoProfile -File "$G" 2>&1 | tr -d '\r')
  [ "$s" != "$last" ] && log "gate: $s"; last=$s
  if [ "$s" = "BUSY hold.req" ]; then ok=$((ok + 1)); else ok=0; fi
  [ $ok -ge 2 ] && break
  [ $(( $(date +%s) - t0 )) -ge 36000 ] && { log "TIMEOUT"; exit 2; }
  sleep 300
done
export PATH="$PWD/port/comb4/shim:$PATH" PC_LOCK_SLOTS=1 PC_LOCK_MINRAM_GB=5
source port/hw/pc_lock.sh
export GOW_WINDOW_DISPLAY2=1
pc_lock_wait "gow2-fc10 (PCSX2 DISPLAY2 window test)" 7200 || { log "lock timeout"; exit 9; }
SHOT=port/pcsx2cmp/runs/smoke/title.png; mkdir -p "$(dirname $SHOT)"; rm -f $SHOT
python -u $O/winwatch.py "$PWD/$O/wt/p2winwatch.log" 75 &
W=$!; sleep 3
timeout 120 python -u port/pcsx2cmp/pcsx2drv.py 25 > $O/wt/p2drv.out 2>&1
wait $W; pc_lock_release
S=$(tail -1 $O/wt/p2winwatch.log); log "winwatch: $S"; log "drv: $(tail -2 $O/wt/p2drv.out | tr '\n' ' ')"
if [[ $S == *"FG_CHANGES 0 "* && $S == *"OUTSIDE_DISPLAY2 0 "* && $S == *"CONSOLES 0 "* ]] && [ -s $SHOT ]; then
  log "P2TEST_PASS"
else
  log "P2TEST_FAIL: suite runs with nop2.req (UNCHECKED items queued in port/fc10/unchecked.txt)"; touch $O/nop2.req
fi
rm -f $O/hold.req; log "HOLD_REMOVED"
# the first gate.sh (started 2026-12-23 21:53) gives up after 10 h: a new one when it is gone
if grep -q GATE_TIMEOUT $O/gate.out || ! powershell -NoProfile -c "if (Get-CimInstance Win32_Process | ? { \$_.CommandLine -match 'port/fc10/gate\.sh' }) { exit 0 } else { exit 1 }"; then
  B="$(cygpath -w "$(command -v bash)")"; W="$(cygpath -w "$PWD")"
  powershell -NoProfile -c "\$p = Start-Process -FilePath '$B' -ArgumentList 'port/fc10/gate.sh' -WorkingDirectory '$W' -WindowStyle Hidden -PassThru; \$p.PriorityClass = 'BelowNormal'; 'new gate pid ' + \$p.Id" >> $L 2>&1
fi
