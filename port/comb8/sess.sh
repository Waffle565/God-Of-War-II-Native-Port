#!/bin/bash
# gow2-comb8 console session (handheld, FTP, runtime default clocks = no clock lines in env.txt; one lock hold for the
# whole session, port/iopnat/sess.sh's SESS_TOKEN scheme). Coordinator queue 2026-12-22: gow2-pgo -> gow2-rz2 -> gow2-tex
# -> gow2-comb8. Waits until a holder matching "rz" has been seen and is gone, then until a "tex" holder has been seen
# and is gone; when rz is gone and no tex holder came within TEX_GRACE s (default 600) while port/switch/out has no
# update_tex* package, it goes right after rz. Hard limit: MAXW s (default 14400 = 4 h) from the start, then it takes
# the next free lock anyway.
#   c1 / c2 / c3: Load from the menu on the RHOD50 / BOG80 / ZEUS10 start cards (LOADCHK ok, irx_reached=0, failsoft=0)
#   c4: Load on the ATLAS235 card, 150 s in the level ([vu1-decl] declined 0 in every window)
#   c5: 3 paired fight rounds update_comb8 (1b) vs update_comb7 (1c), alternating order
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L=port/switch/console.lock
t0=$(date +%s); el() { echo $(( $(date +%s) - t0 )); }
rz=0; rzgone=-1; tex=0; last=""
while [ "$(el)" -lt "${MAXW:-14400}" ]; do
  h=$(cut -d' ' -f1 "$L" 2>/dev/null)
  [ "$h" != "$last" ] && echo "$(date +%T) holder ${h:-none}"; last=$h
  case "$h" in *rz*) rz=1 ;; *tex*) tex=1 ;; esac
  if [ $rz = 1 ] && [ $rzgone -lt 0 ] && [[ "$h" != *rz* ]]; then rzgone=$(el); echo "$(date +%T) rz gone"; fi
  if [ $tex = 1 ] && [[ "$h" != *tex* ]]; then echo "$(date +%T) tex gone: go"; break; fi
  if [ $rzgone -ge 0 ] && [ $tex = 0 ] && [ -z "$h" ] && [ $(( $(el) - rzgone )) -ge "${TEX_GRACE:-600}" ] \
     && ! ls -d port/switch/out/update_tex* >/dev/null 2>&1; then echo "$(date +%T) no tex build / holder: go after rz"; break; fi
  sleep 5
done
echo "$(date +%T) queue wait over after $(el) s"
until lock_take "$L" "gow2-comb8 $(date '+%Y-%m-%d %H:%M') (session c1-c5)" >/dev/null; do sleep 5; done
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
echo "session lock taken $(date '+%H:%M')"
export CONSOLE_HW="$PWD/port/comb8/console_hw_c8.sh" CLOCK_ENV=
C=$PWD/port/fullcheck/cards
UPD=update_comb8 LOAD_STAY=60 MIG_SRC="$C/st_RHOD50.ps2" bash port/comb8/runcon.sh c1 "3"
UPD=update_comb8 LOAD_STAY=60 MIG_SRC="$C/st_BOG80.ps2" bash port/comb8/runcon.sh c2 "3"
UPD=update_comb8 LOAD_STAY=60 MIG_SRC="$C/st_ZEUS10.ps2" bash port/comb8/runcon.sh c3 "3"
UPD=update_comb8 LOAD_STAY=150 MIG_SRC="$C/st_ATLAS235.ps2" bash port/comb8/runcon.sh c4 "3"
UPD=update_comb8 UPD2=${UPD2:-update_comb7} bash port/comb8/runcon.sh c5 "1b 1c 1c 1b 1b 1c"
echo "session done $(date '+%H:%M')"
echo SESS_DONE
