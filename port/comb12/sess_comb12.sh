#!/bin/bash
# comb12 (2026-12-28): console session for update_comb12 (= update_comb11d + GOW_GPU_CUT_MESHSEL on by default, ext gow2-comb12
# ccd69e8; five flags on, env =0 turns each off). ONE package for every arm: the A/B is MESHSEL=0 (env.txt) vs the default.
# Copy of port/c11d/sess_c11d.sh + the crowd-fight letters of port/comb11/sess_comb11.sh; runs through
# port/comb12/runcon_comb12.sh (console script port/c11d/console_hw_c11d.sh: build check EXPECT_SHADERS, default restore
# + read back after every run). One console lock for the session (port/hw/console_lock.sh).
# Letters (package update_comb12, EXPECT_SHADERS 196):
#   B = bench (con_spir38 replay, K = REP_K, default 15), env GOW_GPU_CUT_MESHSEL=0 (= comb11d's behaviour)
#   T = bench, no flag env (all five on)
#   b = crowd fight (Rhodes card copy in claude's folder, GOW_WARP=SPIR38, block held PLAY_SECS, default 230), MESHSEL=0
#   x = crowd fight, no flag env
#   d = b at GPU 384 MHz, c = x at GPU 384 MHz (env.txt GOW_GPU_MHZ=384: the runtime's test-launch clock line; sys-clk
#       config untouched)
# RXENV = extra env for the bench letters (image check: RXENV=GOW_GPU_IMGHASH=1 REP_K=3). RGAP = cooling gap between runs.
# At the start the installed exefs is backed up to port/comb12/exefs_bak/<stamp>/ and must be CURRENT_DEFAULT's md5.
# Every run's end restores CURRENT_DEFAULT and reads it back (else the session stops). The EXIT trap removes the capture,
# runs save_verify (both games, all profiles) and releases the lock. The caller removes env.txt / test cards check and
# runs the POSTCHECK.
#   (default steps, 2026-12-28:) N = phase N of port/c11d/sess_c11d.sh: NO env.txt at all, title menu, claude's per-account
#       card (users/<claude>/play.mcd, removed after); package NPK (default update_comb12), N_INSTALL=1 installs it first,
#       EXPECT_SHADERS = NSH_N (default 196; update_comb11d 195); EXPECT_INSTALLED = the md5 the SD must hold at the start
#   r / s = worst scene (st_RHOD50 card copy, Load + RSTAY s (default 150), port/cpu2ab/aud_sum.py), r = MESHSEL=0, s = default
# usage: [REP_K=15] [RGAP=120] bash port/comb12/sess_comb12.sh BTTB
cd "$(dirname "$0")/../.."
G2="$PWD"; O=port/cpu2ab; C=port/comb12; GS=$C/runs; mkdir -p $GS
source port/hw/console_lock.sh
L=port/switch/console.lock
source port/hw/cur_default.sh
CAPSD=switch/gow2/gswb1.gswb; U=update_comb12; NSH=196
UIDD=$(grep -a '^GOW_MC0=' $O/r54_w_X/run3/env.txt | sed 's#.*/switch/gow2/users/##; s#/.*##')
[ ${#UIDD} = 32 ] || { echo "claude's folder id not found"; exit 1; }
export MIG_PATH=switch/gow2/users/$UIDD/hw_mig.mcd CARD_PATH=switch/gow2/users/$UIDD/hw_test.mcd CLOCK_ENV=""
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
lock_take "$L" "comb12 $(date '+%Y-%m-%d %H:%M') (comb12 $*)" >/dev/null || { echo "lock taken by someone else at go time"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
RED="$G2/port/hw/redact_run.py"
Fg() { (cd "/c/Users/lovas/Claude/God Of War" || exit 1; for k in 1 2 3; do timeout 900 python -I "$RED" python -I tools/switch_ftp.py "$@" && exit 0; sleep 5; done; exit 1); }
endsess() {
  Fg rm $CAPSD >/dev/null 2>&1; Fg ls switch/gow2 2>/dev/null | grep -q 'gswb' && echo "CAPTURE STILL ON THE SD" || echo "capture removed from the SD"
  Fg rm switch/gow2/env.txt >/dev/null 2>&1; Fg ls switch/gow2 2>/dev/null | grep -qE " env.txt[[:space:]]*$" && echo "ENV.TXT STILL ON THE SD" || echo "env.txt not on the SD"
  echo "switch/gow2 now: $(Fg ls switch/gow2 2>/dev/null | awk '{print $NF}' | tr '\n' ' ')"
  echo "claude's folder now: $(Fg ls switch/gow2/users/$UIDD 2>/dev/null | awk '{print $NF}' | tr '\n' ' ')"
  NOLOCK=1 bash $O/save_verify.sh || echo "USER SAVES: read-back failed or changed: STOP"
  lock_release "$L"
}
trap endsess EXIT
trap 'exit 1' TERM INT
s0=$(date +%s); echo "session lock taken $(date '+%H:%M') ($*), CURRENT_DEFAULT $DEFN $DEFM"
[ -f $O/stop.req ] && { echo "stop.req present: not started"; exit 1; }
EX=atmosphere/contents/0100D0D0600C0000/exefs
bk=$C/exefs_bak/$(date +%Y%m%d_%H%M%S); mkdir -p $bk
Fg get $EX/main "$G2/$bk/main" >/dev/null && Fg get $EX/main.npdm "$G2/$bk/main.npdm" >/dev/null || { echo "exefs backup failed: nothing run"; exit 1; }
im=$(md5sum $bk/main | cut -d' ' -f1)
echo "installed exefs backed up to $bk: main $im, main.npdm $(md5sum $bk/main.npdm | cut -d' ' -f1)"
[ "$im" = "${EXPECT_INSTALLED:-$DEFM}" ] || { echo "INSTALLED main $im != expected ${EXPECT_INSTALLED:-$DEFM}: nothing run, STOP"; exit 1; }
BASE="GOW_DK_GPU_TIME=1 GOW_PWR_LOG=1 GOW_THERM_STOP_C=48"; OFF="GOW_GPU_CUT_MESHSEL=0"
REP="GOW_GSW_REPLAY=sdmc:/$CAPSD GOW_GSW_HASH=1"; WARP="GOW_PAD_P1_ONLY=1 GOW_WARP=SPIR38 GOW_WARP_STAY=600"
n=$(ls -d $GS/g[0-9][0-9]_*/ 2>/dev/null | wc -l)
chg() { bash port/clk1/bot.sh cmd charge | tr -d '\r\n '; }
one() { # <B|T|b|x|d|c|N|r|s>
  local k=$1 xe ph o rd ck="" pk=$U sh=$NSH
  case $k in
    N) ph=N; pk=${NPK:-$U}; sh=${NSH_N:-196}; xe="" ;;
    r) ph=R; xe="$BASE $OFF" ;;
    s) ph=R; xe="$BASE" ;;
    B) ph=Tp; xe="$BASE $REP GOW_GSW_REPLAY_K=${REP_K:-15} $OFF${RXENV:+ $RXENV}" ;;
    T) ph=Tp; xe="$BASE $REP GOW_GSW_REPLAY_K=${REP_K:-15}${RXENV:+ $RXENV}" ;;
    b) ph=3; xe="$BASE $WARP $OFF" ;;
    x) ph=3; xe="$BASE $WARP" ;;
    d) ph=3; xe="$BASE $WARP $OFF"; ck="GOW_GPU_MHZ=384" ;;
    c) ph=3; xe="$BASE $WARP"; ck="GOW_GPU_MHZ=384" ;;
    *) echo "bad run $k"; exit 2 ;;
  esac
  [ -f $O/stop.req ] && { echo "$(date +%T) stop.req: skip $k"; return 1; }
  local cdl; cdl=$(grep '^CURRENT_DEFAULT:' docs/status.md | head -1)
  [[ "$cdl" == "CURRENT_DEFAULT: $DEFN main_md5=$DEFM"* ]] || { echo "CURRENT_DEFAULT changed: ${cdl:0:80}"; exit 1; }
  local ti; ti=$(bash port/clk1/bot.sh title | tr -d '\r\n ')
  case "$ti" in ''|0|0000000000000000) bash port/clk1/bot.sh click HOME; sleep 2 ;;
    *) echo "$(date +%T) a title is running before run $k (user?): stopping, console left as is"; exit 5 ;; esac
  bash port/clk1/bot.sh release >/dev/null 2>&1 # (every bot button released before each launch: a held L skips the exefs override)
  local c0 ts0; c0=$(chg); ts0=$(date +%s)
  [ -n "$c0" ] && [ "$c0" -lt 20 ] 2>/dev/null && { echo "battery $c0 % < 20: stopping"; exit 1; }
  if [ $ph = Tp ] && ! Fg ls switch/gow2 2>/dev/null | grep -q "${CAPSD##*/}"; then
    [ -s port/gswb/cap/con_spir38.gswb ] || { echo "no local capture: stopping"; exit 1; }
    cp port/gswb/cap/con_spir38.gswb port/gswb/cap/${CAPSD##*/}; Fg put "$G2/port/gswb/cap/${CAPSD##*/}" ${CAPSD%/*} >/dev/null; rm -f port/gswb/cap/${CAPSD##*/}
    Fg ls switch/gow2 2>/dev/null | grep -q "${CAPSD##*/}" && echo "capture put on the SD" || { echo "capture upload failed: stopping"; exit 1; }
  fi
  n=$((n + 1)); o=$(printf 'g%02d_%s' $n "$k")
  echo "$(date +%T) run $o ($pk phase $ph, env '$xe'${ck:+, clock $ck}) battery $c0 %"
  if [ $ph = N ]; then
    EXPECT_SHADERS=$sh UPD=$pk N_INSTALL=${N_INSTALL:-1} CARD_PATH=switch/gow2/users/$UIDD/play.mcd PROBE_S=${PROBE_S:-90} bash $C/runcon_comb12.sh "runs/$o" N ""
  elif [ $ph = R ]; then
    EXPECT_SHADERS=$sh UPD=$pk LOAD_STAY=${RSTAY:-150} MIG_SRC="$G2/port/fullcheck/cards/st_RHOD50.ps2" bash $C/runcon_comb12.sh "runs/$o" 3 "$xe"
  elif [ $ph = 3 ]; then
    EXPECT_SHADERS=$sh CLOCK_ENV="$ck" UPD=$pk LOAD_STAY=150 MIG_SRC="$G2/port/pcsx2cmp/cards/rhodes.ps2" STAY_CMD="$G2/port/bench1/bench_stay.sh" PLAY_SECS=${PLAY_SECS:-230} \
      bash $C/runcon_comb12.sh "runs/$o" 3 "$xe"
  else
    EXPECT_SHADERS=$sh UPD=$pk PROBE_S=${PROBE_S:-120} ACCEPT_MIN_T=0 bash $C/runcon_comb12.sh "runs/$o" Tp "$xe"
  fi
  echo "run time $(( $(date +%s) - ts0 )) s" | tee -a "$GS/$o.log"
  grep -E "^(installed|ACCEPT|LOADCHK|readback|restored|DEFAULT|exit|launch check|LAUNCH CHECK|save path|build check|phase N)" "$GS/$o.log"
  grep -q "readback md5 $DEFM default $DEFM" "$GS/$o.log" || { echo "RESTORE NOT CONFIRMED in $o: stopping"; exit 1; }
  grep -q "LAUNCH CHECK FAIL" "$GS/$o.log" && { echo "LAUNCH CHECK FAILED in $o: stopping (default restored)"; exit 1; }
  rd=$(ls -d $GS/$o/run* 2>/dev/null | head -1)
  [ -n "$rd" ] && [ -s "$rd/log.txt" ] || { echo "INVALID $o: no log"; return 1; }
  grep -a -h -E "^\[switch\] mode .*clocks" "$rd/log.txt" | head -1
  grep -a -E "^\[gpu-(img|cut)\]|^\[cullsoa|^\[stripsoa|^\[gs-setstage|^\[comb11d\]" "$rd/log.txt" > "$GS/$o.img"
  echo "markers: $(grep -a -m1 '^\[comb11d\]' "$rd/log.txt") | presents lines $(grep -ac '^\[gpu-cut\] presents' "$rd/log.txt") | $(grep -a '^\[gpu-cut\] key' "$rd/log.txt" | sort -u | tr '\n' ' ') | gpu-img lines $(grep -ac '^\[gpu-img\]' "$GS/$o.img")"
  grep -a -E "^\[gsw-(cap|rep)\]|gow2-warp\]|game state 9 -> 11" "$rd/log.txt" > "$GS/$o.gsw"
  [ $ph = N ] && return 0 # (no env.txt: no power meter, no replay)
  python -I -c "
import sys; sys.path.insert(0, '$O'); from longrun import parse
w, p = parse('$rd'); s = max((x[3] for x in p), default=0); c = max((x[4] for x in p), default=0); b = max((x[2] for x in p), default=0)
print('HEAT soc %.1f pcb %.1f bat %.1f C (%d lines)%s' % (s, c, b, len(p), ' OVER LIMIT' if s > 48 or c > 48 or b > 38 or not p else ''))" | tee -a "$GS/$o.log"
  grep -q "OVER LIMIT" "$GS/$o.log" && { echo "heat limit / meter missing: stopping"; exit 1; }
  if [ $ph = R ]; then
    python -I $O/aud_sum.py "$rd/log.txt" 2>/dev/null | tee "$GS/$o.aud" | head -8
  elif [ $ph = 3 ]; then
    grep -aq "gow2-warp\]" "$rd/log.txt" || echo "NOTE: no warp line in $o"
  else
    grep -aq "^\[gsw-rep\] done" "$rd/log.txt" || { echo "REPLAY DID NOT FINISH in $o: stopping"; exit 1; }
  fi
  return 0
}
seq=$1
for (( i = 0; i < ${#seq}; i++ )); do [ $i -gt 0 ] && [ "${RGAP:-0}" -gt 0 ] && { echo "$(date +%T) cooling gap ${RGAP} s"; sleep $RGAP; }; one "${seq:i:1}" || break; done
echo "session done $(date '+%H:%M') ($(( $(date +%s) - s0 )) s)"
echo SESS_DONE
