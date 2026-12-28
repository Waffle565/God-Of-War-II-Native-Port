#!/bin/bash
# sw-clk2 (2026-12-24): copy of port/clk1/sess4.sh (sw-clk1's method, see docs/performance.md "Clock sweep 2026-12-24"),
# output port/clk2. Both arms run update_comb10 (the installed default, md5 d3e05ae0) installed as the test package:
# A = 1785 / 460.8 / 1600 (runtime defaults), C = 1581 / 460.8 / 1600 (GOW_CPU_MHZ=1581). Fight = phase 1b (sw-ab3's
# fight), Rhodes = phase 3 Load of the st_RHOD50 card copy. A0 = 1785 / 307.2 / 1331.2 (optimize-plan.md s.12.3 A0,
# timing-only env: GOW_DK_GPU_TIME=1, and in z2 also GOW_GS_GPU_TIME=2 = fragment / vertex invocations per kind).
# Parity rule (fixed before the runs): C within 1 fps of A on the mean AND on the min (worst 5 s window).
# usage: N0=<first run number - 1> bash port/clk2/sess.sh <hold 1|2>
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
lock_take "$L" "sw-clk2 $(date '+%Y-%m-%d %H:%M') (parity A/C + A0 hold $1)" >/dev/null || { echo "lock taken by someone else at go time"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
s0=$(date +%s); echo "session lock taken $(date '+%H:%M') (hold $1)"
export CONSOLE_HW="$PWD/port/comb8/console_hw_c8.sh"
GT="GOW_DK_GPU_TIME=1"
n=${N0:-0}
chg() { bash port/clk1/bot.sh cmd charge | tr -d '\r\n '; }
one() { # <label> <clock env, "" = runtime defaults> <phase 1b | 3> [extra env, default $GT]
  local lab=$1 ph=$3 u=$DEFN xe=${4:-$GT}; export CLOCK_ENV="$2"
  [ $(( $(date +%s) - s0 + ${EST:-900} )) -le "${CAP:-5400}" ] || { echo "$(date +%T) skip $lab: hold $(( $(date +%s) - s0 )) s, cap"; return 1; }
  [ -f port/clk2/stop.req ] && { echo "$(date +%T) stop.req: skip $lab"; return 1; }
  local cdl; cdl=$(grep '^CURRENT_DEFAULT:' docs/status.md | head -1)
  [[ "$cdl" == "CURRENT_DEFAULT: $DEFN main_md5=$DEFM"* ]] || { echo "CURRENT_DEFAULT changed: ${cdl:0:80}"; exit 1; }
  n=$((n + 1)); local o; o=$(printf 'r%02d_%s' $n "$lab")
  local ti; ti=$(bash port/clk1/bot.sh title | tr -d '\r\n ')
  case "$ti" in ''|0|0000000000000000) bash port/clk1/bot.sh click HOME; sleep 2 ;; esac
  local c0 ts0; c0=$(chg); ts0=$(date +%s)
  [ -n "$c0" ] && [ "$c0" -lt 20 ] 2>/dev/null && { echo "battery $c0 % < 20: stopping"; exit 1; }
  echo "$(date +%T) run $o ($u $ph, clocks '${CLOCK_ENV:-runtime default}', env '$xe') battery $c0 %"
  if [ "$ph" = 3 ]; then UPD=$u LOAD_STAY=${LOAD_STAY:-150} MIG_SRC="$PWD/port/fullcheck/cards/st_RHOD50.ps2" bash port/clk2/runcon.sh "$o" 3 "$xe"
  else UPD=$u bash port/clk2/runcon.sh "$o" $ph "$xe" "" "$xe"; fi
  echo "battery $c0 -> $(chg) % over $(( $(date +%s) - ts0 )) s" | tee -a "port/clk2/$o.log"
  grep -E "^(installed|ACCEPT|LOADCHK|readback|restored|DEFAULT|session|exit)" "port/clk2/$o.log"
  grep -q "readback md5 $DEFM default $DEFM" "port/clk2/$o.log" || { echo "RESTORE NOT CONFIRMED in $o: stopping"; exit 1; }
  grep -q "game did not start" "port/clk2/$o.log" && { echo "game did not start in $o: stopping"; return 1; }
  local rd; rd=$(ls -d port/clk2/$o/run* 2>/dev/null | head -1)
  [ -n "$rd" ] && python port/comb8/grid.py "port/clk2/${o}_montage.jpg" "$rd" 5 320 >/dev/null && python -I port/clk1/absum.py "$rd" && python -I port/clk1/gpusum.py "$rd"
  grep -h -E "^\[switch\] (mode|.*clock)" "$rd/log.txt" 2>/dev/null | sort | uniq -c | head -8
  cat "$rd/env.txt" 2>/dev/null | grep -E "MHZ|GPU_TIME"
  return 0
}
A=""; Cc="GOW_CPU_MHZ=1581"; Z="GOW_GPU_MHZ=307.2 GOW_EMC_MHZ=1331.2"
case $1 in
1) one a_f1 "$A" 1b && one c_f1 "$Cc" 1b && one c_f2 "$Cc" 1b && one a_f2 "$A" 1b &&
   one a_f3 "$A" 1b && one c_f3 "$Cc" 1b ;;
2) EST=600 one a_rh1 "$A" 3 && EST=600 one c_rh1 "$Cc" 3 && EST=600 one c_rh2 "$Cc" 3 && EST=600 one a_rh2 "$A" 3 &&
   one z1_a0 "$Z" 1b && one z2_a0cnt "$Z" 1b "$GT GOW_GS_GPU_TIME=2" ;;
*) echo "usage: sess.sh 1|2"; exit 2 ;;
esac
cat "$(ls -d port/clk2/r*/ | tail -1)final_ls.txt" 2>/dev/null
echo "session done $(date '+%H:%M') ($(( $(date +%s) - s0 )) s)"
echo SESS_DONE
