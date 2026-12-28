#!/bin/bash
# sw-ab3 console session (2026-12-24): copy of port/ab2/sess.sh (sw-ab1's method: handheld, FTP, runtime default clocks,
# one lock hold per invocation with SESS_TOKEN, port/comb8/console_hw_c8.sh once per run so the default is restored +
# its md5 read back after EVERY run, CURRENT_DEFAULT re-read before every run, HOME before each run when nothing runs,
# stop on "game did not start"). Comparator: the installed default update_comb10 (phase Pb).
# usage: N0=<first run number - 1> bash port/ab3/sess.sh <hold>
#   hold 1: update_een2 (lots on by default) vs comb10, 3 adjacent pairs A B B A A B, GOW_DK_GPU_TIME=1 in every run
#           (sw-ab2 M0: it costs nothing visible)
#   hold 2: een2 + GOW_VU1PKT_KCHECK=1 (1y), then een2 Load on hw_mig.mcd (phase 3, LOAD_STAY 60: ACCEPT + LOADCHK)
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
lock_take "$L" "sw-ab3 $(date '+%Y-%m-%d %H:%M') (een2 vs comb10 hold $1)" >/dev/null || { echo "lock taken by someone else at go time"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
s0=$(date +%s); echo "session lock taken $(date '+%H:%M') (hold $1)"
export CONSOLE_HW="$PWD/port/comb8/console_hw_c8.sh" CLOCK_ENV=
GT="GOW_DK_GPU_TIME=1"
E=update_een2
n=${N0:-0}
one() { # <package> <phase> <label> [extra env]
  local u=$1 ph=$2 lab=$3 x=${4:-}
  [ $(( $(date +%s) - s0 + ${EST:-800} )) -le "${CAP:-5400}" ] || { echo "$(date +%T) skip $lab: hold $(( $(date +%s) - s0 )) s, cap"; return 1; }
  [ -f port/ab3/stop.req ] && { echo "$(date +%T) stop.req: skip $lab"; return 1; }
  local cdl; cdl=$(grep '^CURRENT_DEFAULT:' docs/status.md | head -1)
  [[ "$cdl" == "CURRENT_DEFAULT: $DEFN main_md5=$DEFM"* ]] || { echo "CURRENT_DEFAULT changed: ${cdl:0:80}"; exit 1; }
  n=$((n + 1)); local o; o=$(printf 'r%02d_%s' $n "$lab")
  echo "$(date +%T) run $o ($u phase $ph${x:+, env $x})"
  # hold 2 (12:26): after r08's close the home cursor sat on the Controllers icon (custom theme), so the next launches'
  # A opened the grip / order applet ("game did not start"). HOME on the home menu puts the cursor on the first tile.
  local ti; ti=$(bash port/ab3/bot.sh title | tr -d '\r\n ')
  case "$ti" in ''|0|0000000000000000) bash port/ab3/bot.sh click HOME; sleep 2 ;; esac
  if [ "$ph" = 3 ]; then UPD=$u LOAD_STAY=60 bash port/ab3/runcon.sh "$o" "$ph" "$x"
  else UPD=$u bash port/ab3/runcon.sh "$o" "$ph" "$x" "" "$x"; fi
  grep -E "^(installed|ACCEPT|LOADCHK|readback|restored|DEFAULT|session|exit)" "port/ab3/$o.log"
  grep -q "readback md5 $DEFM default $DEFM" "port/ab3/$o.log" || { echo "RESTORE NOT CONFIRMED in $o: stopping"; exit 1; }
  grep -q "game did not start" "port/ab3/$o.log" && { echo "game did not start in $o: stopping"; return 1; }
  local rd; rd=$(ls -d port/ab3/$o/run* 2>/dev/null | head -1)
  [ -n "$rd" ] && python port/comb8/grid.py "port/ab3/${o}_montage.jpg" "$rd" 5 320 >/dev/null && python -I port/ab3/absum.py "$rd" && python -I port/ab3/gpusum.py "$rd"
  grep -h "^\[eenat\]" "$rd/log.txt" 2>/dev/null | sort | uniq -c | head -12
  return 0
}
case $1 in
1) one $E 1b een2 "$GT" && one $DEFN Pb comb10 "$GT" && one $DEFN Pb comb10 "$GT" && one $E 1b een2 "$GT" &&
   one $E 1b een2 "$GT" && one $DEFN Pb comb10 "$GT" ;;
2) one $E 1y een2_kchk "GOW_VU1PKT_KCHECK=1" && one $E 3 een2_load ;;
*) echo "usage: sess.sh 1|2"; exit 2 ;;
esac
cat "$(ls -d port/ab3/r*/ | tail -1)final_ls.txt" 2>/dev/null
echo "session done $(date '+%H:%M') ($(( $(date +%s) - s0 )) s)"
echo SESS_DONE
