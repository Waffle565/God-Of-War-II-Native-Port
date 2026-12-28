#!/bin/bash
# sw-ab1 console session (2026-12-24): port/trim/sess.sh's method (handheld, FTP, runtime default clocks, one lock hold
# with SESS_TOKEN, console script port/comb8/console_hw_c8.sh unchanged, output through port/hw/redact_run.py), but ONE
# console_hw invocation per run, so the script's restore (re-reads CURRENT_DEFAULT, installs it, reads its md5 back,
# deletes the test env / pnach / cards / stores) runs after EVERY run. The comparator is the installed default
# update_comb10 itself (phase Pb); test packages go in as phase 1b / 1y / 3.
#   1) update_een1 vs update_comb10: 1b Pb Pb 1b (ABBA), then 1y = een1 + GOW_VU1PKT_KCHECK=1, then 3 = een1 Load on
#      hw_mig.mcd (LOAD_STAY 60: ACCEPT + LOADCHK)
#   2) update_gl1a (GOW_GS_SETUP_STAGE=1 GOW_GS_LOT1_RING=1 in env.txt) vs comb10: 1b Pb ...
#   3) a third een1 pair, as long as the hold stays under CAP s (default 5400) with EST s (default 800) per run left.
# (GOW_EE_NATIVE=2 check mode is not run: een1 has the 256k dry caps that stall the check-mode game at boot,
#  docs/ee-native-plan.md s. 8.)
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
lock_take "$L" "sw-ab1 $(date '+%Y-%m-%d %H:%M') (een1 / gl1a vs comb10)" >/dev/null || { echo "lock taken by someone else at go time"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
s0=$(date +%s); echo "session lock taken $(date '+%H:%M')"
export CONSOLE_HW="$PWD/port/comb8/console_hw_c8.sh" CLOCK_ENV=
GS="GOW_GS_SETUP_STAGE=1 GOW_GS_LOT1_RING=1"
# coordinator 2026-12-24: 5 functions failed the coverage rule after een1 was built (0 mismatches, too little body
# exercised): off in every een1 run, so the A/B measures only fully verified functions
EO="GOW_EENAT_OFF=0x13BEF8,0x183330,0x11F608,0x1789A8,0x222780"
n=0
one() { # <package> <phase> <label> [extra env]
  local u=$1 ph=$2 lab=$3 x=${4:-}
  [ $(( $(date +%s) - s0 + ${EST:-800} )) -le "${CAP:-5400}" ] || { echo "$(date +%T) skip $lab: hold $(( $(date +%s) - s0 )) s, cap"; return 1; }
  [ -f port/ab1/stop.req ] && { echo "$(date +%T) stop.req: skip $lab"; return 1; }
  local cdl; cdl=$(grep '^CURRENT_DEFAULT:' docs/status.md | head -1)
  [[ "$cdl" == "CURRENT_DEFAULT: $DEFN main_md5=$DEFM"* ]] || { echo "CURRENT_DEFAULT changed: $cdl"; exit 1; }
  n=$((n + 1)); local o; o=$(printf 'r%02d_%s' $n "$lab")
  echo "$(date +%T) run $o ($u phase $ph${x:+, env $x})"
  if [ "$ph" = 3 ]; then UPD=$u LOAD_STAY=60 bash port/ab1/runcon.sh "$o" "$ph" "$x"
  else UPD=$u bash port/ab1/runcon.sh "$o" "$ph" "$x" "" "$x"; fi
  grep -E "^(installed|ACCEPT|LOADCHK|readback|restored|DEFAULT|session|exit)" "port/ab1/$o.log"
  grep -q "readback md5 $DEFM default $DEFM" "port/ab1/$o.log" || { echo "RESTORE NOT CONFIRMED in $o: stopping"; exit 1; }
  local rd; rd=$(ls -d port/ab1/$o/run* 2>/dev/null | head -1)
  [ -n "$rd" ] && python port/comb8/grid.py "port/ab1/${o}_montage.jpg" "$rd" 5 320 >/dev/null && python -I port/ab1/absum.py "$rd"
  return 0
}
one update_een1 1b een1 "$EO" && one $DEFN Pb comb10 && one $DEFN Pb comb10 && one update_een1 1b een1 "$EO" &&
  one update_een1 1y een1_kchk "$EO GOW_VU1PKT_KCHECK=1" && one update_een1 3 een1_load "$EO" &&
  one update_gl1a 1b gl1a "$GS" && one $DEFN Pb comb10 && one $DEFN Pb comb10 && one update_gl1a 1b gl1a "$GS" &&
  one update_een1 1b een1 "$EO" && one $DEFN Pb comb10
cat "$(ls -d port/ab1/r*/ | tail -1)final_ls.txt" 2>/dev/null
echo "session done $(date '+%H:%M') ($(( $(date +%s) - s0 )) s)"
echo SESS_DONE
