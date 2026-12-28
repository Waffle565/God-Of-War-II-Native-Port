#!/bin/bash
# sw-clk3 (2026-12-25): copy of port/clk2/sess.sh (output port/clk3). Arms on the installed default (CURRENT_DEFAULT; update_comb10 then, update_irxfix since 2026-12-25)
# as the test package, GOW_DK_GPU_TIME=1, fight = phase 1b: A = 1785 / 460.8 / 1600 (runtime defaults),
# S = all stock 1020 / 307.2 / 1331.2. Order A S S A (hold 1). Repeat of sw-clk1 r08 for optimize-plan.md s.14.
# hold 3 = job 4: update_stg1 at 1785 / 307.2 / 1331.2 with GOW_DK_GPU_FS=1, then GOW_DK_VSDIAG=1, then flags off at defaults.
# usage: N0=<first run number - 1> bash port/clk3/sess.sh <hold 1|2>
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L=port/switch/console.lock
source port/hw/cur_default.sh # DEFN / DEFM = the CURRENT_DEFAULT line (update_comb11d since 2026-12-28; fallback update_irxfix)
t0=$(date +%s); el() { echo $(( $(date +%s) - t0 )); }
free0=-1; last=""
while :; do
  [ "$(el)" -ge "${MAXW:-3600}" ] && { echo "$(date +%T) QUEUE TIMEOUT after $(el) s: not started"; exit 1; }
  h=$(cut -d' ' -f1 "$L" 2>/dev/null)
  [ "$h" != "$last" ] && echo "$(date +%T) holder ${h:-none}"; last=$h
  if [ -z "$h" ]; then [ $free0 -lt 0 ] && free0=$(el); else free0=-1; fi
  [ $free0 -ge 0 ] && [ $(( $(el) - free0 )) -ge "${QGAP:-60}" ] && { echo "$(date +%T) lock free ${QGAP:-60} s: go"; break; }
  sleep 30
done
lock_take "$L" "sw-clk3 $(date '+%Y-%m-%d %H:%M') (stock S vs A ABBA hold $1)" >/dev/null || { echo "lock taken by someone else at go time"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
s0=$(date +%s); echo "session lock taken $(date '+%H:%M') (hold $1)"
export CONSOLE_HW="$PWD/port/comb8/console_hw_c8.sh"
GT="GOW_DK_GPU_TIME=1"
n=${N0:-0}
chg() { bash port/clk1/bot.sh cmd charge | tr -d '\r\n '; }
one() { # <label> <clock env, "" = runtime defaults> <phase 1b | 3> [extra env, default $GT]
  local lab=$1 ph=$3 u=${PKG:-$DEFN} xe=${4-$GT}; export CLOCK_ENV="$2"
  [ $(( $(date +%s) - s0 + ${EST:-900} )) -le "${CAP:-5400}" ] || { echo "$(date +%T) skip $lab: hold $(( $(date +%s) - s0 )) s, cap"; return 1; }
  [ -f port/clk3/stop.req ] && { echo "$(date +%T) stop.req: skip $lab"; return 1; }
  local cdl; cdl=$(grep '^CURRENT_DEFAULT:' docs/status.md | head -1)
  [[ "$cdl" == "CURRENT_DEFAULT: $DEFN main_md5=$DEFM"* ]] || { echo "CURRENT_DEFAULT changed: ${cdl:0:80}"; exit 1; }
  n=$((n + 1)); local o; o=$(printf 'r%02d_%s' $n "$lab")
  local ti; ti=$(bash port/clk1/bot.sh title | tr -d '\r\n ')
  case "$ti" in ''|0|0000000000000000) bash port/clk1/bot.sh click HOME; sleep 2 ;; esac
  local c0 ts0; c0=$(chg); ts0=$(date +%s)
  [ -n "$c0" ] && [ "$c0" -lt 20 ] 2>/dev/null && { echo "battery $c0 % < 20: stopping"; exit 1; }
  echo "$(date +%T) run $o ($u $ph, clocks '${CLOCK_ENV:-runtime default}', env '$xe') battery $c0 %"
  if [ "$ph" = 3 ]; then UPD=$u LOAD_STAY=${LOAD_STAY:-150} MIG_SRC="$PWD/port/fullcheck/cards/st_RHOD50.ps2" bash port/clk3/runcon.sh "$o" 3 "$xe"
  else UPD=$u bash port/clk3/runcon.sh "$o" $ph "$xe" "" "$xe"; fi
  echo "battery $c0 -> $(chg) % over $(( $(date +%s) - ts0 )) s" | tee -a "port/clk3/$o.log"
  grep -E "^(installed|ACCEPT|LOADCHK|readback|restored|DEFAULT|session|exit)" "port/clk3/$o.log"
  grep -q "readback md5 $DEFM default $DEFM" "port/clk3/$o.log" || { echo "RESTORE NOT CONFIRMED in $o: stopping"; exit 1; }
  grep -q "game did not start" "port/clk3/$o.log" && { echo "game did not start in $o: stopping"; return 1; }
  local rd; rd=$(ls -d port/clk3/$o/run* 2>/dev/null | head -1)
  [ -n "$rd" ] && python port/comb8/grid.py "port/clk3/${o}_montage.jpg" "$rd" 5 320 >/dev/null && python -I port/clk1/absum.py "$rd" && python -I port/clk1/gpusum.py "$rd"
  grep -h -E "^\[switch\] (mode|.*clock)" "$rd/log.txt" 2>/dev/null | sort | uniq -c | head -8
  cat "$rd/env.txt" 2>/dev/null | grep -E "MHZ|GPU_TIME"
  return 0
}
A=""; S="GOW_CPU_MHZ=1020 GOW_GPU_MHZ=307.2 GOW_EMC_MHZ=1331.2"
case $1 in
1) one a_f1 "$A" 1b && one s_f1 "$S" 1b && one s_f2 "$S" 1b && one a_f2 "$A" 1b ;;
2) one s_f3 "$S" 1b && one a_f3 "$A" 1b ;;
3) Z="GOW_GPU_MHZ=307.2 GOW_EMC_MHZ=1331.2" # job 4 (coordinator 2026-12-25): update_stg1 (port/stg1/README.md)
   PKG=update_stg1 one g1_fs "$Z" 1b "$GT GOW_DK_GPU_FS=1" && PKG=update_stg1 one g2_vs "$Z" 1b "$GT GOW_DK_VSDIAG=1" &&
   PKG=update_stg1 one g3_off "$A" 1b "" ;;
4) one s_f3 "$S" 1b && one a_f3 "$A" 1b && Z="GOW_GPU_MHZ=307.2 GOW_EMC_MHZ=1331.2" &&
   PKG=update_stg1 one g1_fs "$Z" 1b "$GT GOW_DK_GPU_FS=1" && PKG=update_stg1 one g2_vs "$Z" 1b "$GT GOW_DK_VSDIAG=1" &&
   PKG=update_stg1 one g3_off "$A" 1b "" ;;
*) echo "usage: sess_j4.sh 1|2|3|4 (4 = 2 then 3)"; exit 2 ;;
esac
cat "$(ls -d port/clk3/r*/ | tail -1)final_ls.txt" 2>/dev/null
echo "session done $(date '+%H:%M') ($(( $(date +%s) - s0 )) s)"
echo SESS_DONE
