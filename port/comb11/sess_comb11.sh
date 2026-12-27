#!/bin/bash
# perf-comb11 (2026-12-27): the combined package (ext gow2-comb11: GOW_VU1_CULLSOA + lot 1a GOW_GS_SETUP_STAGE + GPU cuts
# GOW_GPU_CUT_ATNEVER / GOW_GPU_CUT_KEYS; all off by default) on the GS chain bench and in game. Copy of
# port/slotubo/sess_slotubo.sh. Package U (default update_comb11 = PGO USE build, test only, never a default), UG (default
# update_comb11g = the instrumented GEN build) for the training letters. ON = all four flags.
# Bench (replay of con_spir38, K = REP_K, default 15): B = flags off; X = ON.
# PGO training (UG): P = ON bench K=${PGO_K:-40}; Q = off bench; p = ON in game, Rhodes st_RHOD50 Load + 150 s: the counters
#   (dumped at GOW_PGO_DUMP_AT) pulled to <run>/pgo, the SD folder removed after the run.
# In game (Rhodes card copy in claude's folder, GOW_WARP=SPIR38 crowd fight, block held PLAY_SECS s, default 230): b = off;
#   x = ON; c = x at GPU 384 MHz (env.txt GOW_GPU_MHZ=384, the runtime's test-launch clock line; sys-clk untouched).
# Worst scene (st_RHOD50 card copy, phase 3 Load + LOAD_STAY 150: gameplay + the in-engine cutscene ~30 fps): r = off; s = ON.
# RXENV = extra env (image check: RXENV=GOW_GPU_IMGHASH=1 REP_K=3). Run dirs / logs: port/comb11/runs (gitignored).
# usage: bash port/comb11/sess_comb11.sh BXXB
cd "$(dirname "$0")/../.."
G2="$PWD"; O=port/cpu2ab; GS=port/comb11/runs; mkdir -p $GS
source port/hw/console_lock.sh
L=port/switch/console.lock
source port/hw/cur_default.sh
CAPSD=switch/gow2/gswb1.gswb; U=${U:-update_comb11}; UG=${UG:-update_comb11g}; FAKE_US=${FAKE_US:-500}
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
lock_take "$L" "perf-comb11 $(date '+%Y-%m-%d %H:%M') (comb11 $*)" >/dev/null || { echo "lock taken by someone else at go time"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
RED="$G2/port/hw/redact_run.py"
Fg() { (cd "/c/Users/lovas/Claude/God Of War" || exit 1; for k in 1 2 3; do timeout 900 python -I "$RED" python -I tools/switch_ftp.py "$@" && exit 0; sleep 5; done; exit 1); }
endsess() {
  Fg rm $CAPSD >/dev/null 2>&1; Fg ls switch/gow2 2>/dev/null | grep -q 'gswb' && echo "CAPTURE STILL ON THE SD" || echo "capture removed from the SD"
  pgo_rm
  NOLOCK=1 bash $O/save_verify.sh || echo "USER SAVES: read-back failed or changed: STOP"
  lock_release "$L"
}
TREE() { python -I "$RED" python -I "$G2/port/hw/ftp_tree.py" "$@"; }
pgo_rm() { # the counters folder, retried until a working listing no longer shows it
  for t in 1 2 3 4 5; do TREE rmtree switch/gow2/pgo >/dev/null 2>&1; out=$(Fg ls switch/gow2 2>/dev/null) && [ -n "$out" ] || { sleep 3; continue; }
    echo "$out" | grep -qE " pgo[[:space:]]*$" || { echo "pgo folder not on the SD"; return 0; }; sleep 2; done
  echo "PGO FOLDER NOT VERIFIED GONE"; }
pgo_pull() { # <run dir>: every .gcda by size from the listing (as port/pgo/console_hw_pgo.sh), then the folder removed
  local d=$1/pgo lst want got=0 sz n; mkdir -p "$d"
  lst=$(Fg ls switch/gow2/pgo 2>/dev/null | awk '$NF ~ /[.]gcda$/ {print $5, $NF}')
  want=$(echo "$lst" | grep -c gcda)
  while read -r sz n; do [ -n "$n" ] || continue
    for t in 1 2 3; do [ "$(stat -c %s "$d/$n" 2>/dev/null)" = "$sz" ] && break; rm -f "$d/$n"; Fg get "switch/gow2/pgo/$n" "$G2/$d/$n" >>"$1/pgo_err.txt" 2>&1 </dev/null; done
    [ "$(stat -c %s "$d/$n" 2>/dev/null)" = "$sz" ] && got=$((got + 1))
  done <<< "$lst"
  echo "pgo: $got of $want .gcda pulled ($d); $(grep -a 'pgo. dump' "$1/log.txt" 2>/dev/null | tr '\n' ' ')"
  pgo_rm; }
trap endsess EXIT
trap 'exit 1' TERM INT
s0=$(date +%s); echo "session lock taken $(date '+%H:%M') ($*)"
BASE="GOW_DK_GPU_TIME=1 GOW_PWR_LOG=1 GOW_THERM_STOP_C=48"; ON="GOW_VU1_CULLSOA=1 GOW_GS_SETUP_STAGE=1 GOW_GPU_CUT_ATNEVER=1 GOW_GPU_CUT_KEYS=1"
REP="GOW_GSW_REPLAY=sdmc:/$CAPSD GOW_GSW_HASH=1"; WARP="GOW_PAD_P1_ONLY=1 GOW_WARP=SPIR38 GOW_WARP_STAY=600"
n=$(ls -d $GS/g[0-9][0-9]_*/ 2>/dev/null | wc -l)
chg() { bash port/clk1/bot.sh cmd charge | tr -d '\r\n '; }
one() { # <C|R|W|G>
  local k=$1 xe ph o rd
  local pk=$U
  case $k in
    B) ph=Tp; xe="$BASE $REP GOW_GSW_REPLAY_K=${REP_K:-15}${RXENV:+ $RXENV}" ;;
    X) ph=Tp; xe="$BASE $REP GOW_GSW_REPLAY_K=${REP_K:-15} $ON${RXENV:+ $RXENV}" ;;
    P) ph=Tp; pk=$UG; xe="$BASE $REP GOW_GSW_REPLAY_K=${PGO_K:-40} $ON GOW_PGO_DUMP_AT=${PGO_AT:-120,170}" ;;
    Q) ph=Tp; pk=$UG; xe="$BASE $REP GOW_GSW_REPLAY_K=${PGO_K:-40} GOW_PGO_DUMP_AT=${PGO_AT:-120,170}" ;;
    p) ph=R; pk=$UG; xe="$BASE $ON GOW_PGO_DUMP_AT=${PGO_ATR:-150,200,240}" ;;
    b) ph=3; xe="$BASE $WARP${RXENV:+ $RXENV}" ;;
    x|c) ph=3; xe="$BASE $WARP $ON${RXENV:+ $RXENV}" ;;
    r) ph=R; xe="$BASE${RXENV:+ $RXENV}" ;;
    s) ph=R; xe="$BASE $ON${RXENV:+ $RXENV}" ;;
    *) echo "bad run $k"; exit 2 ;;
  esac
  [ $(( $(date +%s) - s0 + 600 )) -le "${CAP:-14400}" ] || { echo "$(date +%T) skip $k: hold cap"; return 1; }
  [ -f $O/stop.req ] && { echo "$(date +%T) stop.req: skip $k"; return 1; }
  local cdl; cdl=$(grep '^CURRENT_DEFAULT:' docs/status.md | head -1)
  [[ "$cdl" == "CURRENT_DEFAULT: $DEFN main_md5=$DEFM"* ]] || { echo "CURRENT_DEFAULT changed: ${cdl:0:80}"; exit 1; }
  local ti; ti=$(bash port/clk1/bot.sh title | tr -d '\r\n ')
  case "$ti" in ''|0|0000000000000000) bash port/clk1/bot.sh click HOME; sleep 2 ;;
    *) echo "$(date +%T) a title is running before run $k (user?): stopping, console left as is"; exit 5 ;; esac
  bash port/clk1/bot.sh cmd release L >/dev/null 2>&1 # (2026-12-27: a PC crash during bench_stay left L held on the bot pad: Atmosphere's default override key (!L) then launched the base build)
  local c0 ts0; c0=$(chg); ts0=$(date +%s)
  [ -n "$c0" ] && [ "$c0" -lt 20 ] 2>/dev/null && { echo "battery $c0 % < 20: stopping"; exit 1; }
  if [ $ph = Tp ] && ! Fg ls switch/gow2 2>/dev/null | grep -q "${CAPSD##*/}"; then # (the local copy back on the SD for the replays)
    [ -s port/gswb/cap/con_spir38.gswb ] || { echo "no local capture: stopping"; exit 1; }
    cp port/gswb/cap/con_spir38.gswb port/gswb/cap/${CAPSD##*/}; Fg put "$G2/port/gswb/cap/${CAPSD##*/}" ${CAPSD%/*} >/dev/null; rm -f port/gswb/cap/${CAPSD##*/}
    Fg ls switch/gow2 2>/dev/null | grep -q "${CAPSD##*/}" && echo "capture put on the SD" || { echo "capture upload failed: stopping"; exit 1; }
  fi
  n=$((n + 1)); o=$(printf 'g%02d_%s' $n "$k")
  echo "$(date +%T) run $o ($pk phase $ph, env '$xe') battery $c0 %"
  local ck=""; [ "$k" = c ] && ck="GOW_GPU_MHZ=384"
  if [ $ph = 3 ]; then CLOCK_ENV="$ck" UPD=$pk LOAD_STAY=150 MIG_SRC="$G2/port/pcsx2cmp/cards/rhodes.ps2" STAY_CMD="$G2/port/bench1/bench_stay.sh" PLAY_SECS=${PLAY_SECS:-230} \
      bash $O/runcon_walk.sh "../comb11/runs/$o" 3 "$xe"
  elif [ $ph = R ]; then UPD=$pk LOAD_STAY=${RSTAY:-150} MIG_SRC="$G2/port/fullcheck/cards/st_RHOD50.ps2" bash $O/runcon_walk.sh "../comb11/runs/$o" 3 "$xe"
  else UPD=$pk PROBE_S=$([ $pk = $UG ] && echo ${PGO_PROBE:-200} || echo ${PROBE_S:-120}) ACCEPT_MIN_T=0 bash $O/runcon_walk.sh "../comb11/runs/$o" Tp "$xe"; fi
  [ $pk = $UG ] && pgo_pull "$(ls -d $GS/$o/run* 2>/dev/null | head -1)"
  echo "run time $(( $(date +%s) - ts0 )) s" | tee -a "$GS/$o.log"
  grep -E "^(installed|ACCEPT|LOADCHK|readback|restored|DEFAULT|exit|STORE|launch check|LAUNCH CHECK|save path)" "$GS/$o.log"
  grep -q "readback md5 $DEFM default $DEFM" "$GS/$o.log" || { echo "RESTORE NOT CONFIRMED in $o: stopping"; exit 1; }
  grep -q "LAUNCH CHECK FAIL" "$GS/$o.log" && { echo "LAUNCH CHECK FAILED in $o: stopping (default restored)"; exit 1; }
  rd=$(ls -d $GS/$o/run* 2>/dev/null | head -1)
  [ -n "$rd" ] && [ -s "$rd/log.txt" ] || { echo "INVALID $o: no log"; return 1; }
  grep -a -h -E "^\[switch\] mode .*clocks" "$rd/log.txt" | head -1
  grep -a -E "^\[gsw-(cap|rep)\]|gow2-warp\]|game state 9 -> 11" "$rd/log.txt" | tee "$GS/$o.gsw" | cut -c1-330
  grep -a -E "^\[gpu-(img|cut)\]|^\[cullsoa|^\[stripsoa|^\[gs-setstage" "$rd/log.txt" > "$GS/$o.img"; grep -a -E "^\[gpu-cut\] key" "$GS/$o.img" | sort -u | head -3; echo "gpu-img lines $(grep -ac "^\[gpu-img\]" "$GS/$o.img")"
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
