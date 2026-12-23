#!/bin/bash
# gow2-comb10 console session 2 (coordinator 2026-12-23: the session plan split in two, each one lock <= 1.5 h), on the
# worker-only PGO package update_comb10 (profile regenerated on comb10 in session 1), runtime default clocks, handheld:
#   c1 / c2 / c3: Load from the menu on RHOD50 (with GOW_CD_NATIVE=2: [cd-native] ... bad 0) / BOG80 / ZEUS10 (LOADCHK ok,
#       irx_reached=0, failsoft=0); c4: Load on ATLAS235, 150 s ([vu1-decl] declined 0)
#   c5: 1y = a fight on update_comb10 under GOW_VU1PKT_KCHECK=1 (typed VU1 kernels incl. the particle program vs the
#       register-file oracle, on the PGO code)
# Waits until the lock has been free QGAP s (default 60) and build_update_comb10.log says EXIT 0 (MAXW s, default 36000).
# Console script port/comb10/console_hw_c10.sh (session lock).
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L=port/switch/console.lock
t0=$(date +%s); el() { echo $(( $(date +%s) - t0 )); }
free0=-1; last=""
while :; do
  [ "$(el)" -ge "${MAXW:-3600}" ] && { echo "$(date +%T) QUEUE TIMEOUT after $(el) s: not started"; exit 1; }
  h=$(cut -d' ' -f1 "$L" 2>/dev/null)
  [ "$h" != "$last" ] && echo "$(date +%T) holder ${h:-none}"; last=$h
  if [ -z "$h" ]; then [ $free0 -lt 0 ] && free0=$(el); else free0=-1; fi
  ready=0; grep -q "^EXIT 0" port/comb10/build_update_comb10.log 2>/dev/null && grep -q BUILD_DONE port/comb10/build_update_comb10.log && ready=1
  [ $ready = 1 ] && [ $free0 -ge 0 ] && [ $(( $(el) - free0 )) -ge "${QGAP:-60}" ] && { echo "$(date +%T) lock free ${QGAP:-60} s, package ready: go"; break; }
  sleep 5
done
lock_take "$L" "gow2-comb10 $(date '+%Y-%m-%d %H:%M') (session 2: Loads + KCHECK)" >/dev/null || { echo "lock taken by someone else at go time"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
s0=$(date +%s)
echo "session lock taken $(date '+%H:%M')"
export CONSOLE_HW="$PWD/port/comb10/console_hw_c10.sh" CLOCK_ENV=
C=$PWD/port/fullcheck/cards
U=${UPD:-update_comb10}
C=$PWD/port/fullcheck/cards
UPD=$U LOAD_STAY=60 MIG_SRC="$C/st_RHOD50.ps2" bash port/comb10/runcon.sh c1 "3" "GOW_CD_NATIVE=2"
UPD=$U LOAD_STAY=60 MIG_SRC="$C/st_BOG80.ps2" bash port/comb10/runcon.sh c2 "3"
UPD=$U LOAD_STAY=60 MIG_SRC="$C/st_ZEUS10.ps2" bash port/comb10/runcon.sh c3 "3"
UPD=$U LOAD_STAY=150 MIG_SRC="$C/st_ATLAS235.ps2" bash port/comb10/runcon.sh c4 "3"
UPD=$U bash port/comb10/runcon.sh c5 "1y" "" "" "GOW_VU1PKT_KCHECK=1"
echo "session done $(date '+%H:%M') ($(( $(date +%s) - s0 )) s)"
echo SESS_DONE
