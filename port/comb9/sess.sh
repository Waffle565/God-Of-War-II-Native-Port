#!/bin/bash
# gow2-comb9 console session (handheld, FTP, runtime default clocks = no clock lines in env.txt; one lock hold for the
# whole session, SESS_TOKEN scheme of port/comb8/sess.sh; console script port/comb8/console_hw_c8.sh, unchanged).
# Coordinator queue 2026-12-23: gow2-tex (holding), gow2-pgo2 (its lock token says "gow2-pgo": port/pgo/runcon.sh
# AGENT=gow2-pgo), then us. Waits until a holder matching QAFTER (default "pgo") has been seen and is gone, then until the
# lock has been free for QGAP s (default 180) in a row; MAXW s (default 36000 = 10 h) without that -> exit, not run.
#   c1 / c2 / c3: Load from the menu on the RHOD50 / BOG80 / ZEUS10 start cards (LOADCHK ok, irx_reached=0, failsoft=0)
#   c4: Load on the ATLAS235 card, 150 s in the level ([vu1-decl] declined 0 in every window)
#   c5: 3 paired fight rounds update_comb9 (1b) vs update_comb8 (1c), alternating order (ABBAAB)
#   c6: tie-break pair (1c 1b) when the c5 means are within TIE fps (default 3) or the three pairs disagree in sign,
#       only while the session is under CAP s (default 6000) at that point
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L=port/switch/console.lock
t0=$(date +%s); el() { echo $(( $(date +%s) - t0 )); }
seen=0; gone=-1; free0=-1; last=""
while :; do
  [ "$(el)" -ge "${MAXW:-36000}" ] && { echo "$(date +%T) QUEUE TIMEOUT after $(el) s: not started"; exit 1; }
  h=$(cut -d' ' -f1 "$L" 2>/dev/null)
  [ "$h" != "$last" ] && echo "$(date +%T) holder ${h:-none}"; last=$h
  [[ "$h" =~ ${QAFTER:-pgo} ]] && { seen=1; gone=-1; }
  if [ $seen = 1 ] && [ $gone -lt 0 ] && ! [[ "$h" =~ ${QAFTER:-pgo} ]]; then gone=$(el); echo "$(date +%T) ${QAFTER:-pgo} gone"; fi
  if [ -z "$h" ]; then [ $free0 -lt 0 ] && free0=$(el); else free0=-1; fi
  if [ $gone -ge 0 ] && [ $free0 -ge 0 ] && [ $(( $(el) - free0 )) -ge "${QGAP:-180}" ]; then echo "$(date +%T) lock free ${QGAP:-180} s after ${QAFTER:-pgo}: go"; break; fi
  sleep 5
done
lock_take "$L" "gow2-comb9 $(date '+%Y-%m-%d %H:%M') (session c1-c6)" >/dev/null || { echo "lock taken by someone else at go time"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
s0=$(date +%s)
echo "session lock taken $(date '+%H:%M')"
export CONSOLE_HW="$PWD/port/comb8/console_hw_c8.sh" CLOCK_ENV=
C=$PWD/port/fullcheck/cards
UPD=update_comb9 LOAD_STAY=60 MIG_SRC="$C/st_RHOD50.ps2" bash port/comb9/runcon.sh c1 "3"
UPD=update_comb9 LOAD_STAY=60 MIG_SRC="$C/st_BOG80.ps2" bash port/comb9/runcon.sh c2 "3"
UPD=update_comb9 LOAD_STAY=60 MIG_SRC="$C/st_ZEUS10.ps2" bash port/comb9/runcon.sh c3 "3"
UPD=update_comb9 LOAD_STAY=150 MIG_SRC="$C/st_ATLAS235.ps2" bash port/comb9/runcon.sh c4 "3"
UPD=update_comb9 UPD2=update_comb8 bash port/comb9/runcon.sh c5 "1b 1c 1c 1b 1b 1c"
fps() { python -I port/gpu11/gssum.py "$1/log.txt" 2>/dev/null | grep " fight " | sed 's/.* fps \([0-9.]*\).*/\1/' | head -1; }
v=$(for s in "" _2 _3; do echo "$(fps port/comb9/c5/run1b$s) $(fps port/comb9/c5/run1c$s)"; done)
echo "c5 fight fps (comb9 comb8): $(echo "$v" | tr '\n' ',')"
tie=$(echo "$v" | awk -v T="${TIE:-3}" 'NF==2 {n++; d=$1-$2; s+=d; if (d>0) p++; else m++} END {if (n<3) {print 1; exit} a=s/n; if (a<0) a=-a; print (a<T || (p>0 && m>0)) ? 1 : 0}')
if [ "$tie" = 1 ] && [ $(( $(date +%s) - s0 )) -lt "${CAP:-6000}" ]; then
  echo "close: tie-break pair c6"
  UPD=update_comb9 UPD2=update_comb8 bash port/comb9/runcon.sh c6 "1c 1b"
else
  echo "no tie-break (tie=$tie, session $(( $(date +%s) - s0 )) s)"
fi
echo "session done $(date '+%H:%M') ($(( $(date +%s) - s0 )) s)"
echo SESS_DONE
