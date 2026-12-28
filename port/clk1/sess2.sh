#!/bin/bash
# sw-clk1 clock sweep (2026-12-24): copy of port/ab3/sess.sh (sw-ab3's method: handheld, FTP, the installed default
# update_comb10 in phase Pb, GOW_DK_GPU_TIME=1, one lock hold per invocation with SESS_TOKEN, console_hw_c8.sh once per
# run so the default is restored + its md5 read back after EVERY run and env.txt removed (its original state: absent),
# CURRENT_DEFAULT re-read before every run, HOME before each run when nothing runs). The clocks go into env.txt through
# console_hw_c8.sh's CLOCK_ENV (GOW_CPU_MHZ / GOW_GPU_MHZ / GOW_EMC_MHZ, read by ps2_switch_runtime.cpp startClocks;
# empty = the comb10 runtime defaults 1785 / 1600 / 460.8). Battery % (botbase charge) read before and after each run.
# usage: N0=<first run number - 1> bash port/clk1/sess2.sh <hold>   (sess2.sh = sess.sh + phase 3 and holds 2 / 3 with the EMC A/B; sess.sh was running hold 1 when they were added)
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
  sleep 5
done
lock_take "$L" "sw-clk1 $(date '+%Y-%m-%d %H:%M') (clock sweep hold $1)" >/dev/null || { echo "lock taken by someone else at go time"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
s0=$(date +%s); echo "session lock taken $(date '+%H:%M') (hold $1)"
export CONSOLE_HW="$PWD/port/comb8/console_hw_c8.sh"
GT="GOW_DK_GPU_TIME=1"
n=${N0:-0}
chg() { bash port/clk1/bot.sh cmd charge | tr -d '\r\n '; }
one() { # <label> <clock env, "" = runtime defaults> [phase: Pb (default, the fight) or 3 (Load on hw_mig.mcd, another level)]
  local lab=$1 ph=${3:-Pb}; export CLOCK_ENV="$2"
  [ $(( $(date +%s) - s0 + ${EST:-900} )) -le "${CAP:-5400}" ] || { echo "$(date +%T) skip $lab: hold $(( $(date +%s) - s0 )) s, cap"; return 1; }
  [ -f port/clk1/stop.req ] && { echo "$(date +%T) stop.req: skip $lab"; return 1; }
  local cdl; cdl=$(grep '^CURRENT_DEFAULT:' docs/status.md | head -1)
  [[ "$cdl" == "CURRENT_DEFAULT: $DEFN main_md5=$DEFM"* ]] || { echo "CURRENT_DEFAULT changed: ${cdl:0:80}"; exit 1; }
  n=$((n + 1)); local o; o=$(printf 'r%02d_%s' $n "$lab")
  local ti; ti=$(bash port/clk1/bot.sh title | tr -d '\r\n ')
  case "$ti" in ''|0|0000000000000000) bash port/clk1/bot.sh click HOME; sleep 2 ;; esac
  local c0 ts0; c0=$(chg); ts0=$(date +%s)
  [ -n "$c0" ] && [ "$c0" -lt 20 ] 2>/dev/null && { echo "battery $c0 % < 20: stopping"; exit 1; }
  echo "$(date +%T) run $o ($ph, clocks '${CLOCK_ENV:-runtime default}') battery $c0 %"
  if [ "$ph" = 3 ]; then UPD=$DEFN LOAD_STAY=${LOAD_STAY:-180} bash port/clk1/runcon.sh "$o" 3 "$GT"  # the default as "test"
  else UPD=$DEFN bash port/clk1/runcon.sh "$o" Pb "$GT" "" "$GT"; fi
  echo "battery $c0 -> $(chg) % over $(( $(date +%s) - ts0 )) s" | tee -a "port/clk1/$o.log"
  grep -E "^(installed|ACCEPT|LOADCHK|readback|restored|DEFAULT|session|exit)" "port/clk1/$o.log"
  grep -q "readback md5 $DEFM default $DEFM" "port/clk1/$o.log" || { echo "RESTORE NOT CONFIRMED in $o: stopping"; exit 1; }
  grep -q "game did not start" "port/clk1/$o.log" && { echo "game did not start in $o: stopping"; return 1; }
  local rd; rd=$(ls -d port/clk1/$o/run* 2>/dev/null | head -1)
  [ -n "$rd" ] && python port/comb8/grid.py "port/clk1/${o}_montage.jpg" "$rd" 5 320 >/dev/null && python -I port/clk1/absum.py "$rd" && python -I port/clk1/gpusum.py "$rd"
  grep -h -E "^\[switch\] (mode|.*clock)" "$rd/log.txt" 2>/dev/null | sort | uniq -c | head -8
  cat "$rd/env.txt" 2>/dev/null | grep MHZ
  return 0
}
MX=""; C=GOW_CPU_MHZ; G=GOW_GPU_MHZ; E=GOW_EMC_MHZ
case $1 in
1) one a_max "$MX" && one e_gpuemc0 "$C=1785 $G=0 $E=0" && one b1_gpu384 "$G=384" && one b2_gpu307 "$G=307.2" &&
   one c1_cpu1581 "$C=1581" && one c2_cpu1224 "$C=1224" ;;
# EMC A/B (coordinator 2026-12-24): A = EMC 1600 (runtime default), B = EMC 1331.2 (GOW_EMC_MHZ=1331.2: the system's
# handheld rate, as logged at start), CPU 1785 / GPU 460.8; fight A B B A A B (a2 = the first A), Load scene A B B A
2) one c3_cpu1020 "$C=1020" && one d_stock "$C=1020 $G=307.2 $E=1331.2" && one a2_max "$MX" &&
   one emc1331_f1 "$E=1331.2" && one emc1331_f2 "$E=1331.2" && one emc1600_f2 "$MX" ;;
3) one emc1600_f3 "$MX" && one emc1331_f3 "$E=1331.2" &&
   one emc1600_l1 "$MX" 3 && one emc1331_l1 "$E=1331.2" 3 && one emc1331_l2 "$E=1331.2" 3 && one emc1600_l2 "$MX" 3 ;;
*) echo "usage: sess2.sh 1|2|3"; exit 2 ;;
esac
cat "$(ls -d port/clk1/r*/ | tail -1)final_ls.txt" 2>/dev/null
echo "session done $(date '+%H:%M') ($(( $(date +%s) - s0 )) s)"
echo SESS_DONE
