#!/bin/bash
# comb12 (2026-12-28): port/c11d/sess_walk_d.sh with arm D = update_comb12 (NO flag env: its five flags on by default), the installed-default session after the comb12 install. Was: c11d copy of port/cpu2ab/sess_walk_w.sh.
# fair-long2 (2026-12-26): arms X = update_irxp1 + GOW_PAD_P1_ONLY=1 (bot pad No1 only), Y = update_irxp1 without it (TEST package, NOT a default).
# fair-heat5 (2026-12-26): copy of sess_walk.sh with arm W = update_irxwarp1 (irxpwr2 + warp hook, port/irxwarp, NOT a default).
# sw-cpu2ab level walk + thermal-stop test (2026-12-25): copy of sess_heat.sh. Arms: A = the default (update_irxfix),
# T = update_irxpwr2 (update_irxpwr1 + the thermal stop, ext gow2-irxpwr2, NOT a default) + GOW_PWR_LOG=1
# GOW_THERM_STOP_C=${THERM_C:-48}. Groups (all phase 3 = Load from a card copy, runcon_walk.sh / console_hw_walk.sh):
#   t = thermal-stop test, st_RHOD50 card, STAY_CMD therm_stay.sh (attacks while the game runs, ends when it exits)
#   w = level walk, card $WCARD (port/fullcheck/cards/st_<LEVEL>.ps2), STAY_CMD walk_stay.sh (the operator drives
#       with drive.sh until port/cpu2ab/walk.end, WALK_MAX s (default 1140) or the game ends)
#   h = r20's heat scene: phase 1 New Game arena fight kept going by checkpoint restarts (reload_cycle_heat2.sh =
#       reload_cycle_heat.sh + a title check before every press, cycle_heat.cfg), HSECS s of cycles (default 3600)
# usage: [THERM_C=44] [WCARD=...] [HSECS=1200] bash port/cpu2ab/sess_walk.sh <group> <arms>
# sw-cpu2ab heat hour (2026-12-25): copy of sess.sh with arm P = update_irxpwr1 (update_irxfix + power meter, ext gow2-irxpwr
# 448be2a, NOT a default) + GOW_PWR_LOG=1, and group h17 = phase 1 (New Game fight, reload_cycle.sh via STAY_CMD) at 1785,
# runcon_heat.sh / console_hw_heat.sh. The installed default is restored after every run as in sess.sh.
# sw-cpu2ab (2026-12-25): console A/B of the cpu2 line (docs/performance.md "cpu2 A/B 2026-12-25"), session template
# port/clk3/sess.sh. Arms: A = update_irxfix (the installed default, run as the test package), B = update_cpu2 flags off,
# C = update_cpu2 + GOW_GS_DRAWCACHE=1 GOW_W1_SETUP=1 GOW_VIF_PLAN=1 GOW_GSOUT_REF=1; GOW_DK_GPU_TIME=1 in every arm.
# Groups: f17 = fight (phase 1b) at 1785 / 460.8 / 1600 (runtime defaults), f10 = fight at CPU 1020 / 460.8 / 1600,
# r17 = Rhodes (phase 3, st_RHOD50 card copy, LOAD_STAY 150, LOADCHK) at 1785. One hold = one block "<group> <arms>",
# e.g. "f17 ABCCBA"; every valid run is appended to port/cpu2ab/<group>.lst (the pair manifest of ab.py).
# usage: bash port/cpu2ab/sess.sh <group> <arm sequence> [<group> <arm sequence> ...]
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L=port/switch/console.lock
source port/hw/cur_default.sh
O=port/cpu2ab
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
lock_take "$L" "comb12 $(date '+%Y-%m-%d %H:%M') (walk / thermal stop $*)" >/dev/null || { echo "lock taken by someone else at go time"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
verify_saves() { NOLOCK=1 bash $O/save_verify.sh || echo "USER SAVES: read-back failed or changed: STOP"; }
trap 'verify_saves; lock_release "$L"' EXIT # (coordinator 2026-12-25: the user's saves read back after every session)
trap 'exit 1' TERM INT
s0=$(date +%s); echo "session lock taken $(date '+%H:%M') ($*)"
GT="GOW_DK_GPU_TIME=1"
FL="GOW_GS_DRAWCACHE=1 GOW_W1_SETUP=1 GOW_VIF_PLAN=1 GOW_GSOUT_REF=1"
n=$(ls -d $O/r[0-9][0-9]_*/ 2>/dev/null | wc -l)
chg() { bash port/clk1/bot.sh cmd charge | tr -d '\r\n '; }
one() { # <group> <arm A|B|C>
  local grp=$1 arm=$2 u xe ck ph cpu card=""
  case $arm in A) u=$DEFN; xe=$GT ;; B) u=update_cpu2; xe=$GT ;; P) u=update_irxpwr1; xe="$GT GOW_PWR_LOG=1" ;; T) u=update_irxpwr2; xe="$GT GOW_PWR_LOG=1 GOW_THERM_STOP_C=${THERM_C:-48}" ;; W) u=update_irxwarp1; xe="$GT GOW_PWR_LOG=1 GOW_THERM_STOP_C=${THERM_C:-48}" ;; D) u=update_comb12; xe="$GT GOW_PWR_LOG=1 GOW_THERM_STOP_C=${THERM_C:-48}" ;; Z) u=update_comb11; xe="$GT GOW_PWR_LOG=1 GOW_THERM_STOP_C=${THERM_C:-48} GOW_VU1_CULLSOA=1 GOW_GS_SETUP_STAGE=1 GOW_GPU_CUT_ATNEVER=1 GOW_GPU_CUT_KEYS=1" ;; X) u=update_irxp1; xe="$GT GOW_PWR_LOG=1 GOW_THERM_STOP_C=${THERM_C:-48} GOW_PAD_P1_ONLY=1" ;; Y) u=update_irxp1; xe="$GT GOW_PWR_LOG=1 GOW_THERM_STOP_C=${THERM_C:-48}" ;; C) u=update_cpu2; xe="$GT $FL" ;; *) echo "bad arm $arm"; exit 2 ;; esac
  case $grp in f17) ck=""; ph=1b; cpu=1785000000 ;; f10) ck="GOW_CPU_MHZ=1020 GOW_GPU_MHZ=460.8 GOW_EMC_MHZ=1600"; ph=1b; cpu=1020000000 ;;
    r17) ck=""; ph=3; cpu=1785000000 ;; h17) ck=""; ph=${HPH:-1}; cpu=1785000000 ;;
    t) ck=""; ph=3; cpu=1785000000; card="$PWD/port/fullcheck/cards/st_RHOD50.ps2"; export STAY_CMD="$PWD/$O/therm_stay.sh" ;;
    w) ck=""; ph=3; cpu=1785000000; card="${WCARD:?WCARD}"; export STAY_CMD="${W_STAY:-$PWD/$O/walk_stay.sh}" ;; # (fair-series: W_STAY=play_stay.sh)
    tp) ck=""; ph=Tp; cpu=1785000000 ;; # (fair-heat4: temperature probe before the cold hour, console_hw_walk.sh phase Tp)
    wn) ck=""; ph=1; cpu=1785000000; export STAY_CMD="$PWD/$O/walk_stay.sh" ;; # (fair-heat4: walk from a New Game, after the debug save; the st_ cards gave no control, r27 / r28)
    h) ck=""; ph=${HPH:-1}; cpu=1785000000; export STAY_CMD="$PWD/$O/reload_cycle_heat2.sh" CYCLE_CFG="$PWD/$O/cycle_heat.cfg" STAY_SECS="${HSECS:-3600}" ;; *) echo "bad group $grp"; exit 2 ;; esac
  export CLOCK_ENV="$ck"
  xe="$xe${XENV:+ $XENV}"
  if [ -n "${WARP_SEQ:-}" ]; then # (fair-series 2026-12-26: one warp level per run, e.g. WARP_SEQ="PEGA30 SPIR37 SPIR38" with "w XXX")
    local wl; wl=${WARP_SEQ%% *}; WARP_SEQ=${WARP_SEQ#"$wl"}; WARP_SEQ=${WARP_SEQ# }; xe="$xe GOW_WARP=$wl GOW_WARP_STAY=${WARP_STAY:-600}"
  fi # (long runs: XENV=GOW_PWR_LOG=1 etc.; RSTAY= LOAD_STAY of r17, default 150)
  [ $(( $(date +%s) - s0 + ${EST:-780} )) -le "${CAP:-5400}" ] || { echo "$(date +%T) skip $grp $arm: hold $(( $(date +%s) - s0 )) s, cap"; return 1; }
  [ -f $O/stop.req ] && { echo "$(date +%T) stop.req: skip $grp $arm"; return 1; }
  local cdl; cdl=$(grep '^CURRENT_DEFAULT:' docs/status.md | head -1)
  [[ "$cdl" == "CURRENT_DEFAULT: $DEFN main_md5=$DEFM"* ]] || { echo "CURRENT_DEFAULT changed: ${cdl:0:80}"; exit 1; }
  n=$((n + 1)); local o; o=$(printf 'r%02d_%s_%s' $n "$grp" "$arm")
  local ti; ti=$(bash port/clk1/bot.sh title | tr -d '\r\n ')
  case "$ti" in ''|0|0000000000000000) bash port/clk1/bot.sh click HOME; sleep 2 ;;
    *) [ -n "${USERCHK:-}" ] && { echo "$(date +%T) a title is running before $grp $arm (user?): stopping, console left as is"; exit 1; } ;; esac # (perf-bench: USERCHK=1)
  local c0 ts0; c0=$(chg); ts0=$(date +%s)
  [ -n "$c0" ] && [ "$c0" -lt 20 ] 2>/dev/null && { echo "battery $c0 % < 20: stopping"; exit 1; }
  echo "$(date +%T) run $o ($u $ph, clocks '${CLOCK_ENV:-runtime default}', env '$xe') battery $c0 %"
  if [ "$ph" = 3 ]; then UPD=$u LOAD_STAY=${RSTAY:-150} MIG_SRC="${card:-$PWD/port/fullcheck/cards/st_RHOD50.ps2}" bash $O/runcon_walk.sh "$o" 3 "$xe"
  else UPD=$u bash $O/runcon_walk.sh "$o" "$ph" "$xe"; fi
  echo "run time $(( $(date +%s) - ts0 )) s" | tee -a "$O/$o.log"
  grep -E "^(installed|ACCEPT|LOADCHK|readback|restored|DEFAULT|session|exit|STORE)" "$O/$o.log"
  grep -q "readback md5 $DEFM default $DEFM" "$O/$o.log" || { echo "RESTORE NOT CONFIRMED in $o: stopping"; exit 1; }
  grep -E "^(launch check|LAUNCH CHECK)" "$O/$o.log"
  grep -q "LAUNCH CHECK FAIL" "$O/$o.log" && { echo "LAUNCH CHECK FAILED in $o: stopping the session (default restored)"; exit 1; }
  grep -q "game did not start" "$O/$o.log" && { echo "game did not start in $o: stopping"; return 1; }
  local rd ok=1; rd=$(ls -d $O/$o/run* 2>/dev/null | head -1)
  [ -n "$rd" ] || { echo "INVALID $o: no run dir"; echo "# invalid $arm $o (no run dir)" >> $O/$grp.lst; return 0; }
  python port/comb8/grid.py "$O/${o}_montage.jpg" "$rd" 5 320 >/dev/null
  local cl; cl=$(grep -a -h -E "^\[switch\] mode .*clocks" "$rd/log.txt" | head -1); echo "$cl"
  [[ "$cl" == "[switch] mode handheld;"* ]] || { echo "NOT HANDHELD"; ok=0; }
  [[ "$cl" == *"-> $cpu (rc=0), emc "*" -> 1600000000 (rc=0), gpu "*" -> 460800000 (rc=0)"* ]] || { echo "CLOCK LINE WRONG"; ok=0; }
  grep -q "^ACCEPT ok" "$O/$o.log" || ok=0
  [ "$ph" = 3 ] && { grep -q "^LOADCHK ok" "$O/$o.log" || ok=0; }
  grep -E "^(run1|10-min|LIMITS|HEAT)" "$O/$o.log"
  grep -E "MHZ|GPU_TIME|DRAWCACHE|W1_SETUP|VIF_PLAN|GSOUT_REF" "$rd/env.txt" | tr '\n' ' '; echo
  echo "$arm $rd" > $O/one.lst; python -I $O/ab.py $O/one.lst x-y | sed -n 3p; rm -f $O/one.lst
  if [ $ok = 1 ]; then echo "$arm $rd" >> $O/$grp.lst; else echo "INVALID $o"; echo "# invalid $arm $rd" >> $O/$grp.lst; fi
  return 0
}
while [ $# -ge 2 ]; do
  g=$1; seq=$2; shift 2
  for (( i = 0; i < ${#seq}; i++ )); do one "$g" "${seq:i:1}" || break 2; done
done
cat "$(ls -d $O/r*/ | tail -1)final_ls.txt" 2>/dev/null
echo "session done $(date '+%H:%M') ($(( $(date +%s) - s0 )) s)"
echo SESS_DONE
