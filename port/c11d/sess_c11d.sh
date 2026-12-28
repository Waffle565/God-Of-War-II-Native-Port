#!/bin/bash
# c11d (2026-12-28): console session for update_comb11d (= update_comb11 with GOW_VU1_CULLSOA / GOW_GS_SETUP_STAGE /
# GOW_GPU_CUT_ATNEVER / GOW_GPU_CUT_KEYS on by default, ext gow2-comb11 851e067). Reduced copy of port/comb11/sess_comb11.sh,
# runs through port/c11d/runcon_c11d.sh (console script port/c11d/console_hw_c11d.sh). One console lock for the session.
# Letters:
#   X = update_comb11 + the four flags in env.txt, GS chain bench (con_spir38 replay, K = REP_K, default 15)
#   D = update_comb11d with NO flag in env.txt, the same bench
#   N = phase N: NO env.txt at all, title menu, claude's per-account card (a copy of hw_test.mcd as users/<claude>/play.mcd,
#       removed after); package NPK (default update_comb11d), N_INSTALL=1 installs it first (0: the installed default as it
#       is), EXPECT_SHADERS = NSH (default 195; update_irxfix 193)
# At the start (before any run): the installed exefs (main + main.npdm) is copied to port/c11d/exefs_bak/<stamp>/ and its
# main md5 must equal EXPECT_INSTALLED (default: the CURRENT_DEFAULT md5), else nothing is run.
# Every run's end restores CURRENT_DEFAULT (read back by md5): the session stops unless it is confirmed. The EXIT trap
# removes the capture, runs save_verify (both games, all profiles) and releases the lock. The caller runs the POSTCHECK.
# usage: [REP_K=15] [NPK=..] [N_INSTALL=0|1] [NSH=193] [EXPECT_INSTALLED=<md5>] bash port/c11d/sess_c11d.sh XDDX
cd "$(dirname "$0")/../.."
G2="$PWD"; O=port/cpu2ab; C=port/c11d; GS=$C/runs; mkdir -p $GS
source port/hw/console_lock.sh
L=port/switch/console.lock
source port/hw/cur_default.sh
CAPSD=switch/gow2/gswb1.gswb
UIDD=$(grep -a '^GOW_MC0=' $O/r54_w_X/run3/env.txt | sed 's#.*/switch/gow2/users/##; s#/.*##')
[ ${#UIDD} = 32 ] || { echo "claude's folder id not found"; exit 1; }
export MIG_PATH=switch/gow2/users/$UIDD/hw_mig.mcd CLOCK_ENV=""
t0=$(date +%s); el() { echo $(( $(date +%s) - t0 )); }
free0=-1; last=""
while :; do
  [ "$(el)" -ge "${MAXW:-3600}" ] && { echo "$(date +%T) QUEUE TIMEOUT after $(el) s: not started"; exit 1; }
  h=$(cut -d' ' -f1 "$L" 2>/dev/null)
  [ "$h" != "$last" ] && echo "$(date +%T) holder ${h:-none}"; last=$h
  if [ -z "$h" ]; then [ $free0 -lt 0 ] && free0=$(el); else free0=-1; fi
  [ $free0 -ge 0 ] && [ $(( $(el) - free0 )) -ge "${QGAP:-30}" ] && { echo "$(date +%T) lock free: go"; break; }
  sleep 10
done
lock_take "$L" "c11d $(date '+%Y-%m-%d %H:%M') (comb11d $*)" >/dev/null || { echo "lock taken by someone else at go time"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
RED="$G2/port/hw/redact_run.py"
Fg() { (cd "/c/Users/lovas/Claude/God Of War" || exit 1; for k in 1 2 3; do timeout 900 python -I "$RED" python -I tools/switch_ftp.py "$@" && exit 0; sleep 5; done; exit 1); }
endsess() {
  Fg rm $CAPSD >/dev/null 2>&1; Fg ls switch/gow2 2>/dev/null | grep -q 'gswb' && echo "CAPTURE STILL ON THE SD" || echo "capture removed from the SD"
  NOLOCK=1 bash $O/save_verify.sh || echo "USER SAVES: read-back failed or changed: STOP"
  lock_release "$L"
}
trap endsess EXIT
trap 'exit 1' TERM INT
s0=$(date +%s); echo "session lock taken $(date '+%H:%M') ($*), CURRENT_DEFAULT $DEFN $DEFM"
[ -f $O/stop.req ] && { echo "stop.req present: not started"; exit 1; }
# the installed exefs, backed up before anything is written
EX=atmosphere/contents/0100D0D0600C0000/exefs
bk=$C/exefs_bak/$(date +%Y%m%d_%H%M%S); mkdir -p $bk
Fg get $EX/main "$G2/$bk/main" >/dev/null && Fg get $EX/main.npdm "$G2/$bk/main.npdm" >/dev/null || { echo "exefs backup failed: nothing run"; exit 1; }
im=$(md5sum $bk/main | cut -d' ' -f1)
echo "installed exefs backed up to $bk: main $im, main.npdm $(md5sum $bk/main.npdm | cut -d' ' -f1)"
[ "$im" = "${EXPECT_INSTALLED:-$DEFM}" ] || { echo "INSTALLED main $im != expected ${EXPECT_INSTALLED:-$DEFM}: nothing run, STOP"; exit 1; }
BASE="GOW_DK_GPU_TIME=1 GOW_PWR_LOG=1 GOW_THERM_STOP_C=48"; ON="GOW_VU1_CULLSOA=1 GOW_GS_SETUP_STAGE=1 GOW_GPU_CUT_ATNEVER=1 GOW_GPU_CUT_KEYS=1"
REP="GOW_GSW_REPLAY=sdmc:/$CAPSD GOW_GSW_HASH=1"
n=$(ls -d $GS/g[0-9][0-9]_*/ 2>/dev/null | wc -l)
chg() { bash port/clk1/bot.sh cmd charge | tr -d '\r\n '; }
one() { # <X|D|N>
  local k=$1 xe ph o rd pk sh=195
  case $k in
    X) ph=Tp; pk=update_comb11; xe="$BASE $REP GOW_GSW_REPLAY_K=${REP_K:-15} $ON${RXENV:+ $RXENV}" ;;
    D) ph=Tp; pk=update_comb11d; xe="$BASE $REP GOW_GSW_REPLAY_K=${REP_K:-15}${RXENV:+ $RXENV}" ;;
    N) ph=N; pk=${NPK:-update_comb11d}; sh=${NSH:-195}; xe="" ;;
    *) echo "bad run $k"; exit 2 ;;
  esac
  [ -f $O/stop.req ] && { echo "$(date +%T) stop.req: skip $k"; return 1; }
  local cdl; cdl=$(grep '^CURRENT_DEFAULT:' docs/status.md | head -1)
  [[ "$cdl" == "CURRENT_DEFAULT: $DEFN main_md5=$DEFM"* ]] || { echo "CURRENT_DEFAULT changed: ${cdl:0:80}"; exit 1; }
  local ti; ti=$(bash port/clk1/bot.sh title | tr -d '\r\n ')
  case "$ti" in ''|0|0000000000000000) bash port/clk1/bot.sh click HOME; sleep 2 ;;
    *) echo "$(date +%T) a title is running before run $k (user?): stopping, console left as is"; exit 5 ;; esac
  bash port/clk1/bot.sh release >/dev/null 2>&1
  local c0 ts0; c0=$(chg); ts0=$(date +%s)
  [ -n "$c0" ] && [ "$c0" -lt 20 ] 2>/dev/null && { echo "battery $c0 % < 20: stopping"; exit 1; }
  if [ $ph = Tp ] && ! Fg ls switch/gow2 2>/dev/null | grep -q "${CAPSD##*/}"; then
    [ -s port/gswb/cap/con_spir38.gswb ] || { echo "no local capture: stopping"; exit 1; }
    cp port/gswb/cap/con_spir38.gswb port/gswb/cap/${CAPSD##*/}; Fg put "$G2/port/gswb/cap/${CAPSD##*/}" ${CAPSD%/*} >/dev/null; rm -f port/gswb/cap/${CAPSD##*/}
    Fg ls switch/gow2 2>/dev/null | grep -q "${CAPSD##*/}" && echo "capture put on the SD" || { echo "capture upload failed: stopping"; exit 1; }
  fi
  n=$((n + 1)); o=$(printf 'g%02d_%s' $n "$k")
  echo "$(date +%T) run $o ($pk phase $ph, env '$xe') battery $c0 %"
  if [ $ph = N ]; then
    EXPECT_SHADERS=$sh UPD=$pk N_INSTALL=${N_INSTALL:-1} CARD_PATH=switch/gow2/users/$UIDD/play.mcd PROBE_S=${PROBE_S:-90} bash $C/runcon_c11d.sh "runs/$o" N ""
  else
    EXPECT_SHADERS=$sh UPD=$pk CARD_PATH=switch/gow2/users/$UIDD/hw_test.mcd PROBE_S=${PROBE_S:-120} ACCEPT_MIN_T=0 bash $C/runcon_c11d.sh "runs/$o" Tp "$xe"
  fi
  echo "run time $(( $(date +%s) - ts0 )) s" | tee -a "$GS/$o.log"
  grep -E "^(installed|ACCEPT|LOADCHK|readback|restored|DEFAULT|exit|launch check|LAUNCH CHECK|save path|build check|phase N|marker|\[comb11d\]|\[gpu-cut\]|\[mc2\]|\[gow2-hw\])" "$GS/$o.log"
  grep -q "readback md5 $DEFM default $DEFM" "$GS/$o.log" || { echo "RESTORE NOT CONFIRMED in $o: stopping"; exit 1; }
  grep -q "LAUNCH CHECK FAIL" "$GS/$o.log" && { echo "LAUNCH CHECK FAILED in $o: stopping (default restored)"; exit 1; }
  rd=$(ls -d $GS/$o/run* 2>/dev/null | head -1)
  [ -n "$rd" ] && [ -s "$rd/log.txt" ] || { echo "INVALID $o: no log"; return 1; }
  grep -a -E "^\[gpu-(img|cut)\]|^\[cullsoa|^\[stripsoa|^\[gs-setstage|^\[comb11d\]" "$rd/log.txt" > "$GS/$o.img"
  echo "markers: $(grep -a -m1 '^\[comb11d\]' "$rd/log.txt") | atnever lines $(grep -ac '^\[gpu-cut\] presents' "$rd/log.txt") | $(grep -a '^\[gpu-cut\] key' "$rd/log.txt" | sort -u | tr '\n' ' ')"
  if [ $ph = Tp ]; then
    grep -a -E "^\[gsw-(cap|rep)\]" "$rd/log.txt" > "$GS/$o.gsw"
    grep -aq "^\[gsw-rep\] done" "$rd/log.txt" || { echo "REPLAY DID NOT FINISH in $o: stopping"; exit 1; }
    python -I -c "
import sys; sys.path.insert(0, '$O'); from longrun import parse
w, p = parse('$rd'); s = max((x[3] for x in p), default=0); c = max((x[4] for x in p), default=0); b = max((x[2] for x in p), default=0)
print('HEAT soc %.1f pcb %.1f bat %.1f C (%d lines)%s' % (s, c, b, len(p), ' OVER LIMIT' if s > 48 or c > 48 or b > 38 or not p else ''))" | tee -a "$GS/$o.log"
    grep -q "OVER LIMIT" "$GS/$o.log" && { echo "heat limit / meter missing: stopping"; exit 1; }
  fi
  return 0
}
seq=$1
for (( i = 0; i < ${#seq}; i++ )); do one "${seq:i:1}" || break; done
echo "session done $(date '+%H:%M') ($(( $(date +%s) - s0 )) s)"
echo SESS_DONE
