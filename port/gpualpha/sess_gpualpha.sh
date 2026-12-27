#!/bin/bash
# perf-gpualpha (2026-12-27): GS chain bench session (replay of con_spir38, K = REP_K, default 15); copy of
# port/gpuvs/sess_gpuvs.sh. Package U (default update_gpualpha1 = ext gow2-gpualpha, test only, never a default). The kept
# GPU cuts (GOW_GPU_CUT_ATNEVER=1 GOW_GPU_CUT_KEYS=1) and GOW_DK_GPU_FS=1 (print only) are on in EVERY letter.
# Letters: B = cuts; S = cuts + GOW_GPU_CUT_MESHSEL=1 (the lever); N = cuts + GOW_DK_DIAG_NOFILL=2 and Q = N +
# GOW_DK_NOBARRIER=3 (diagnostics, wrong picture: the barrier share of the no-fragment floor; these two always run
# update_gpuvs4, which has NOFILL). RXENV = extra env (e.g. GOW_GPU_IMGHASH=1 for the image check).
cd "$(dirname "$0")/../.."
G2="$PWD"; O=port/cpu2ab; GS=port/gpualpha
source port/hw/console_lock.sh
L=port/switch/console.lock
source port/hw/cur_default.sh
CAPSD=switch/gow2/gswb1.gswb; U=${U:-update_gpualpha1}; FAKE_US=${FAKE_US:-500}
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
  [ $free0 -ge 0 ] && [ $(( $(el) - free0 )) -ge "${QGAP:-10}" ] && { echo "$(date +%T) lock free: go"; break; }
  sleep 10
done
lock_take "$L" "perf-gpualpha $(date '+%Y-%m-%d %H:%M') (GS chain bench $*)" >/dev/null || { echo "lock taken by someone else at go time"; exit 1; }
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
s0=$(date +%s); echo "session lock taken $(date '+%H:%M') ($*)"
BASE="GOW_DK_GPU_TIME=1 GOW_PWR_LOG=1 GOW_THERM_STOP_C=48"; CUTS="GOW_GPU_CUT_ATNEVER=1 GOW_GPU_CUT_KEYS=1 GOW_DK_GPU_FS=1"
n=$(ls -d $GS/g[0-9][0-9]_*/ 2>/dev/null | wc -l)
chg() { bash port/clk1/bot.sh cmd charge | tr -d '\r\n '; }
one() { # <C|R|W|G>
  local k=$1 xe ph o rd
  local u=$U
  case $k in
    B) ph=Tp; xe="$BASE GOW_GSW_REPLAY=sdmc:/$CAPSD GOW_GSW_REPLAY_K=${REP_K:-15} GOW_GSW_HASH=1 $CUTS${RXENV:+ $RXENV}" ;;
    S) ph=Tp; xe="$BASE GOW_GSW_REPLAY=sdmc:/$CAPSD GOW_GSW_REPLAY_K=${REP_K:-15} GOW_GSW_HASH=1 $CUTS GOW_GPU_CUT_MESHSEL=1${RXENV:+ $RXENV}" ;;
    N) ph=Tp; u=update_gpuvs4; xe="$BASE GOW_GSW_REPLAY=sdmc:/$CAPSD GOW_GSW_REPLAY_K=${REP_K:-15} GOW_GSW_HASH=1 $CUTS GOW_DK_DIAG_NOFILL=2${RXENV:+ $RXENV}" ;;
    Q) ph=Tp; u=update_gpuvs4; xe="$BASE GOW_GSW_REPLAY=sdmc:/$CAPSD GOW_GSW_REPLAY_K=${REP_K:-15} GOW_GSW_HASH=1 $CUTS GOW_DK_DIAG_NOFILL=2 GOW_DK_NOBARRIER=3${RXENV:+ $RXENV}" ;;
    *) echo "bad run $k"; exit 2 ;;
  esac
  [ $(( $(date +%s) - s0 + 600 )) -le "${CAP:-14400}" ] || { echo "$(date +%T) skip $k: hold cap"; return 1; }
  [ -f $O/stop.req ] && { echo "$(date +%T) stop.req: skip $k"; return 1; }
  local cdl; cdl=$(grep '^CURRENT_DEFAULT:' docs/status.md | head -1)
  [[ "$cdl" == "CURRENT_DEFAULT: $DEFN main_md5=$DEFM"* ]] || { echo "CURRENT_DEFAULT changed: ${cdl:0:80}"; exit 1; }
  local ti; ti=$(bash port/clk1/bot.sh title | tr -d '\r\n ')
  case "$ti" in ''|0|0000000000000000) bash port/clk1/bot.sh click HOME; sleep 2 ;;
    *) echo "$(date +%T) a title is running before run $k (user?): stopping, console left as is"; exit 5 ;; esac
  # (2026-12-27 after the PC crash: a held virtual L made Atmosphere skip the exefs override): every virtual button released
  local bt; for bt in A B X Y L R ZL ZR PLUS MINUS DLEFT DUP DRIGHT DDOWN LSTICK RSTICK HOME CAPTURE; do bash port/clk1/bot.sh cmd release $bt >/dev/null 2>&1; done
  local c0 ts0; c0=$(chg); ts0=$(date +%s)
  [ -n "$c0" ] && [ "$c0" -lt 20 ] 2>/dev/null && { echo "battery $c0 % < 20: stopping"; exit 1; }
  if [ $ph != 3 ] && ! Fg ls switch/gow2 2>/dev/null | grep -q "${CAPSD##*/}"; then # (the local copy back on the SD for the replays)
    [ -s port/gswb/cap/con_spir38.gswb ] || { echo "no local capture: stopping"; exit 1; }
    cp port/gswb/cap/con_spir38.gswb port/gswb/cap/${CAPSD##*/}; Fg put "$G2/port/gswb/cap/${CAPSD##*/}" ${CAPSD%/*} >/dev/null; rm -f port/gswb/cap/${CAPSD##*/}
    Fg ls switch/gow2 2>/dev/null | grep -q "${CAPSD##*/}" && echo "capture put on the SD" || { echo "capture upload failed: stopping"; exit 1; }
  fi
  n=$((n + 1)); o=$(printf 'g%02d_%s' $n "$k")
  echo "$(date +%T) run $o ($u phase $ph, env '$xe') battery $c0 %"
  local ck=""; [ "$k" = c ] && ck="GOW_GPU_MHZ=384"
  if [ $ph = 3 ]; then CLOCK_ENV="$ck" UPD=$u LOAD_STAY=150 MIG_SRC="$G2/port/pcsx2cmp/cards/rhodes.ps2" STAY_CMD="$G2/port/bench1/bench_stay.sh" PLAY_SECS=${PLAY_SECS:-230} \
      bash $O/runcon_walk.sh "../gpualpha/$o" 3 "$xe"
  else UPD=$u PROBE_S=${PROBE_S:-120} ACCEPT_MIN_T=0 bash $O/runcon_walk.sh "../gpualpha/$o" Tp "$xe"; fi
  echo "run time $(( $(date +%s) - ts0 )) s" | tee -a "$GS/$o.log"
  grep -E "^(installed|ACCEPT|LOADCHK|readback|restored|DEFAULT|exit|STORE|launch check|LAUNCH CHECK|save path)" "$GS/$o.log"
  grep -q "readback md5 $DEFM default $DEFM" "$GS/$o.log" || { echo "RESTORE NOT CONFIRMED in $o: stopping"; exit 1; }
  grep -q "LAUNCH CHECK FAIL" "$GS/$o.log" && { echo "LAUNCH CHECK FAILED in $o: stopping (default restored)"; exit 1; }
  rd=$(ls -d $GS/$o/run* 2>/dev/null | head -1)
  [ -n "$rd" ] && [ -s "$rd/log.txt" ] || { echo "INVALID $o: no log"; return 1; }
  grep -a -h -E "^\[switch\] mode .*clocks" "$rd/log.txt" | head -1
  # the expected build: deko3d shader count (update_gpualpha1 196, update_gpuvs4 195); else INVALID, stop
  local want=196; [ "$u" = update_gpuvs4 ] && want=195
  grep -aq "deko3d renderer: $want shaders" "$rd/log.txt" || { echo "INVALID $o: not the expected build ($(grep -a -o 'deko3d renderer: [0-9]* shaders' "$rd/log.txt" | head -1), want $want): stopping"; exit 1; }
  grep -a -E "^\[gsw-(cap|rep)\]|gow2-warp\]|game state 9 -> 11" "$rd/log.txt" | tee "$GS/$o.gsw" | cut -c1-330
  grep -a -E "^\[gs-dk-gpu|^\[gs-dk\] draws=|^\[gow-perf\]" "$rd/log.txt" > "$GS/$o.dk"; grep -a -E "^\[gpu-(img|cut)\]" "$rd/log.txt" > "$GS/$o.img"; echo "dk lines $(wc -l < "$GS/$o.dk")"; echo "gpu-img lines $(grep -ac "^\[gpu-img\]" "$GS/$o.img")"
  python -I -c "
import sys; sys.path.insert(0, '$O'); from longrun import parse
w, p = parse('$rd'); s = max((x[3] for x in p), default=0); c = max((x[4] for x in p), default=0); b = max((x[2] for x in p), default=0)
print('HEAT soc %.1f pcb %.1f bat %.1f C (%d lines)%s' % (s, c, b, len(p), ' OVER LIMIT' if s > 48 or c > 48 or b > 38 or not p else ''))" | tee -a "$GS/$o.log"
  grep -q "OVER LIMIT" "$GS/$o.log" && { echo "heat limit / meter missing: stopping"; exit 1; }
  if [ $ph = 3 ]; then
    grep -aq "gow2-warp\]" "$rd/log.txt" || echo "NOTE: no warp line in $o"
  else
    grep -aq "^\[gsw-rep\] done" "$rd/log.txt" || { echo "REPLAY DID NOT FINISH in $o: stopping"; exit 1; }
  fi
  return 0
}
seq=$1
for (( i = 0; i < ${#seq}; i++ )); do one "${seq:i:1}" || break; done
echo "session done $(date '+%H:%M') ($(( $(date +%s) - s0 )) s)"
echo SESS_DONE
