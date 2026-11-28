#!/usr/bin/env bash
# gow2-fullcheck2: rerun the level-start hang items (port only, same flow as fullcheck.py) to catch a hang with the
# GOW_THREAD_WATCH=15 EE thread logs. usage: port/fullcheck/hangrep.sh <rounds> <LEVEL> ...  -> runs/hang_<L>_<n>/
cd "$(dirname "$0")/../.."
source port/hw/pc_lock.sh
R=$1; shift
G='48:ldown,50:x,54:x,78:lup*3,82:square*0.2,83:square*0.2,84:square*0.2,85:triangle*0.4,87:lleft*2,90:square*0.2,91:square*0.2,92:triangle*0.4,94:x*0.2,95:lright*2,98:square*0.2,99:square*0.2,100:triangle*0.4'
C='62,64,66,68,70,72,74,76,81,86,93,99,104'
for n in $(seq ${START:-1} $R); do for L in "$@"; do
  pc_lock_wait "gow2-fullcheck (hang rerun $L)" 14400 || exit 9
  CARD_FROM=port/fullcheck/cards/st_$L.ps2 timeout 200 bash port/fullcheck/run_port.sh "$PWD/port/fullcheck/runs/hang_${L}_$n" 108 "$G" "$C" | tail -1
  pc_lock_release
  last=$(grep "gow2-fps" port/fullcheck/runs/hang_${L}_$n/run.log | tail -1 | sed 's/.*t=\([0-9.]*\).*/\1/')
  echo "$L round $n: last fps line t=$last $( [ "${last%.*}" -lt 80 ] && echo HANG )"
done; done
echo HANGREP_DONE
