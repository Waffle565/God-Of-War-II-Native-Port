#!/bin/bash
# sw-ab2 console session (2026-12-24): port/ab1/sess.sh's method unchanged (handheld, FTP, runtime default clocks, one
# lock hold per invocation with SESS_TOKEN, console script port/comb8/console_hw_c8.sh, output through
# port/hw/redact_run.py, ONE console_hw invocation per run so the default is restored + its md5 read back after EVERY
# run; CURRENT_DEFAULT re-read before every run). The comparator is the installed default update_comb10 (phase Pb).
# usage: N0=<first run number - 1> bash port/ab2/sess.sh <hold>
#   hold 1: update_gl1a (GOW_GS_SETUP_STAGE=1 GOW_GS_LOT1_RING=1) vs comb10, 3 adjacent pairs A B B A A B
#   hold 3: the een1 pair alone (hold 2's pair failed to start, see the HOME guard in one())
#   hold 2: M0 GPU time (GOW_DK_GPU_TIME=1) on comb10 and on gl1a, separate runs (the pairs stay free of it);
#           then, if EEN_ENV is set (eenat-PERF's env line for een1 with every native off), an ABBA pair een1 / comb10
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
lock_take "$L" "sw-ab2 $(date '+%Y-%m-%d %H:%M') (gl1a vs comb10 hold $1)" >/dev/null || { echo "lock taken by someone else at go time"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
s0=$(date +%s); echo "session lock taken $(date '+%H:%M') (hold $1)"
export CONSOLE_HW="$PWD/port/comb8/console_hw_c8.sh" CLOCK_ENV=
GS="GOW_GS_SETUP_STAGE=1 GOW_GS_LOT1_RING=1"
GT="GOW_DK_GPU_TIME=1"
n=${N0:-0}
one() { # <package> <phase> <label> [extra env]
  local u=$1 ph=$2 lab=$3 x=${4:-}
  [ $(( $(date +%s) - s0 + ${EST:-800} )) -le "${CAP:-5400}" ] || { echo "$(date +%T) skip $lab: hold $(( $(date +%s) - s0 )) s, cap"; return 1; }
  [ -f port/ab2/stop.req ] && { echo "$(date +%T) stop.req: skip $lab"; return 1; }
  local cdl; cdl=$(grep '^CURRENT_DEFAULT:' docs/status.md | head -1)
  [[ "$cdl" == "CURRENT_DEFAULT: $DEFN main_md5=$DEFM"* ]] || { echo "CURRENT_DEFAULT changed: ${cdl:0:80}"; exit 1; }
  n=$((n + 1)); local o; o=$(printf 'r%02d_%s' $n "$lab")
  echo "$(date +%T) run $o ($u phase $ph${x:+, env $x})"
  # hold 2 (12:26): after r08's close the home cursor sat on the Controllers icon (custom theme), so the next launches'
  # A opened the grip / order applet ("game did not start"). HOME on the home menu puts the cursor on the first tile.
  local ti; ti=$(bash port/ab2/bot.sh title | tr -d '\r\n ')
  case "$ti" in ''|0|0000000000000000) bash port/ab2/bot.sh click HOME; sleep 2 ;; esac
  UPD=$u bash port/ab2/runcon.sh "$o" "$ph" "$x" "" "$x"
  grep -E "^(installed|ACCEPT|LOADCHK|readback|restored|DEFAULT|session|exit)" "port/ab2/$o.log"
  grep -q "readback md5 $DEFM default $DEFM" "port/ab2/$o.log" || { echo "RESTORE NOT CONFIRMED in $o: stopping"; exit 1; }
  grep -q "game did not start" "port/ab2/$o.log" && { echo "game did not start in $o: stopping"; return 1; }
  local rd; rd=$(ls -d port/ab2/$o/run* 2>/dev/null | head -1)
  [ -n "$rd" ] && python port/comb8/grid.py "port/ab2/${o}_montage.jpg" "$rd" 5 320 >/dev/null && python -I port/ab2/absum.py "$rd"
  return 0
}
case $1 in
1) one update_gl1a 1b gl1a "$GS" && one $DEFN Pb comb10 && one $DEFN Pb comb10 && one update_gl1a 1b gl1a "$GS" &&
   one update_gl1a 1b gl1a "$GS" && one $DEFN Pb comb10 ;;
2) one $DEFN Pb comb10_gt "$GT" && one update_gl1a 1b gl1a_gt "$GS $GT" &&
   { [ -z "${EEN_ENV:-}" ] || { one update_een1 1b een1off "$EEN_ENV" && one $DEFN Pb comb10 && one $DEFN Pb comb10 &&
     one update_een1 1b een1off "$EEN_ENV"; }; } ;;
3) one update_een1 1b een1off "$EEN_ENV" && one $DEFN Pb comb10 && one $DEFN Pb comb10 &&
   one update_een1 1b een1off "$EEN_ENV" ;;
*) echo "usage: sess.sh 1|2"; exit 2 ;;
esac
cat "$(ls -d port/ab2/r*/ | tail -1)final_ls.txt" 2>/dev/null
echo "session done $(date '+%H:%M') ($(( $(date +%s) - s0 )) s)"
echo SESS_DONE
