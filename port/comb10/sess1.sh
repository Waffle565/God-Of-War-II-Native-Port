#!/bin/bash
# gow2-comb10 console session 1 (handheld, FTP, one lock hold, SESS_TOKEN; console script port/comb10/console_hw_c10.sh
# = console_hw_pgo.sh + session lock). Coordinator 2026-12-23: the old profile (/root/pgo-data, comb7 sources) no
# longer matches comb10's VU1 sources (coverage-mismatch), so the profile is generated again on comb10:
#   p1 / p2 / p3 = gow2-pgo's con1.sh on update_comb10gen (PS2X_PGO=GEN, max clocks as then): M + two fights (1x),
#     Load RHOD50 + 120 s, Load BOG80 + 120 s; each run's .gcda pulled to <run>/pgo (merge: port/pgo/merge.sh)
#   then, while the session is under CAP s (default 4500) before each, the non-PGO candidate update_comb10a at the
#   runtime's default clocks: c1 Load RHOD50 with GOW_CD_NATIVE=2, c2 BOG80, c3 ZEUS10 (LOADCHK ok, irx 0, failsoft 0),
#   c4 ATLAS235 150 s ([vu1-decl] declined 0)
# Queue: waits until a holder matching QAFTER (default "wprof") has been seen and is gone, then QGAP s (default 180) of
# free lock in a row and for the GEN package (build_update_comb10gen.log EXIT 0); MAXW s (default 36000) without that -> exit, not run.
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L=port/switch/console.lock
t0=$(date +%s); el() { echo $(( $(date +%s) - t0 )); }
seen=0; gone=-1; free0=-1; last=""
while :; do
  [ "$(el)" -ge "${MAXW:-36000}" ] && { echo "$(date +%T) QUEUE TIMEOUT after $(el) s: not started"; exit 1; }
  h=$(cut -d' ' -f1 "$L" 2>/dev/null)
  [ "$h" != "$last" ] && echo "$(date +%T) holder ${h:-none}"; last=$h
  [[ "$h" =~ ${QAFTER:-wprof} ]] && { seen=1; gone=-1; }
  if [ $seen = 1 ] && [ $gone -lt 0 ] && ! [[ "$h" =~ ${QAFTER:-wprof} ]]; then gone=$(el); echo "$(date +%T) ${QAFTER:-wprof} gone"; fi
  if [ -z "$h" ]; then [ $free0 -lt 0 ] && free0=$(el); else free0=-1; fi
  ready=0; grep -q "^EXIT 0" port/comb10/build_update_comb10gen.log 2>/dev/null && grep -q BUILD_DONE port/comb10/build_update_comb10gen.log && ready=1
  if [ $ready = 1 ] && [ $gone -ge 0 ] && [ $free0 -ge 0 ] && [ $(( $(el) - free0 )) -ge "${QGAP:-180}" ]; then echo "$(date +%T) lock free ${QGAP:-180} s after ${QAFTER:-wprof}: go"; break; fi
  sleep 5
done
lock_take "$L" "gow2-comb10 $(date '+%Y-%m-%d %H:%M') (session 1: GEN p1-p3 + comb10a c1-c4)" >/dev/null || { echo "lock taken by someone else at go time"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
s0=$(date +%s); se() { echo $(( $(date +%s) - s0 )); }
echo "session lock taken $(date '+%H:%M')"
export CONSOLE_HW="$PWD/port/comb10/console_hw_c10.sh"
C=$PWD/port/fullcheck/cards
UPD=update_comb10gen bash port/comb10/runcon.sh p1 "M 1x 1x" "GOW_PGO_DUMP_AT=80,165" "GOW_PGO_DUMP_AT=150,300"
UPD=update_comb10gen LOAD_STAY=120 MIG_SRC="$C/st_RHOD50.ps2" bash port/comb10/runcon.sh p2 "3" "GOW_PGO_DUMP_AT=100,190"
UPD=update_comb10gen LOAD_STAY=120 MIG_SRC="$C/st_BOG80.ps2" bash port/comb10/runcon.sh p3 "3" "GOW_PGO_DUMP_AT=100,190"
echo "GEN done $(date '+%H:%M') ($(se) s): $(grep -h '^pgo:' port/comb10/p1.log port/comb10/p2.log port/comb10/p3.log 2>/dev/null | sed 's/ (.*//' | tr '\n' ',')"
export CLOCK_ENV=
cap() { [ "$(se)" -lt "${CAP:-4500}" ] || { echo "skip $1: session at $(se) s"; return 1; }; }
cap c1 && UPD=update_comb10a LOAD_STAY=60 MIG_SRC="$C/st_RHOD50.ps2" bash port/comb10/runcon.sh c1 "3" "GOW_CD_NATIVE=2"
cap c2 && UPD=update_comb10a LOAD_STAY=60 MIG_SRC="$C/st_BOG80.ps2" bash port/comb10/runcon.sh c2 "3"
cap c3 && UPD=update_comb10a LOAD_STAY=60 MIG_SRC="$C/st_ZEUS10.ps2" bash port/comb10/runcon.sh c3 "3"
cap c4 && UPD=update_comb10a LOAD_STAY=150 MIG_SRC="$C/st_ATLAS235.ps2" bash port/comb10/runcon.sh c4 "3"
echo "session done $(date '+%H:%M') ($(se) s)"
echo SESS_DONE
