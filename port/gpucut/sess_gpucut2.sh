#!/bin/bash
# perf-gpucut (2026-12-27): GPU census cuts on the GS chain bench (sess_gpucut2.sh = sess_gpucut.sh with X / b / g / x, no capture letter; copy of port/gswl1/sess_gswl1.sh; package U, default
# update_gpucut1 = ext gow2-gpucut, test only, never a default). Letters (replay of the 40-frame crowd-fight capture
# port/gswb/cap/con_spir38.gswb, K = REP_K, default 15): B = flags off; A = GOW_GPU_CUT_ATNEVER=1 (cut 1a); K = GOW_GPU_CUT_KEYS=1
# (cut 4, keys 020000 / 00cc21); T = GOW_GPU_CUT_TILEBAR=$TILE (cut 2, default 2); G = A + K + T (all GPU cuts);
# L = GOW_GS_SETUP_STAGE=1 (lot 1a, GS thread); X = G + L (the combined package). In game (phase 3: Rhodes card,
# GOW_WARP=SPIR38 crowd fight, block held PLAY_SECS s, default 230, bench_stay.sh): b = flags off, g = G, x = X. RXENV = extra env for every run (the
# image check: RXENV=GOW_GPU_IMGHASH=1 REP_K=3; [gpu-img] / [gpu-cut] lines -> port/gpucut/<run>.img).
# Original header (gswl1 / gswb):
# Runs (letters): C = capture (phase 3: Rhodes card copy in claude's folder, GOW_WARP=SPIR38, L1 block held by
#   port/bench1/bench_stay.sh, capture of 300 full frames at GOW_GSW_CAPTURE_AT s, GOW_GSW_HASH=1, the file on the SD at
#   $CAPSD, pulled to port/gswb/cap/ (gitignored)); R = replay (phase Tp: boot to the title, no game key, the replay starts
#   at 40 s, K=5, hash on); W = R + GOW_GSW_FAKE_WORKER_US=$FAKE_US; G = R + GOW_GSW_FAKE_GST_US=$FAKE_US.
# g01 (2026-12-27 02:38): the crowd fight is ~3.4 MB per frame on the console (in-place REF segments; PC scene 76 KB):
#   300 frames would be ~1 GB, so the capture is 40 frames (~136 MB, GOW_GSW_CAPTURE_MB 160) until the format dedups pages.
# Every run: GOW_DK_GPU_TIME=1 GOW_PWR_LOG=1 GOW_THERM_STOP_C=48, runtime default clocks (1785 / 460.8 / 1600), handheld.
# After each run: [gsw-*] lines -> port/gswb/<run>.gsw, SoC / PCB / battery maxima (stop above 48 / 48 / 38).
# At the end: the capture is deleted from the SD (the local copy stays, gitignored). Not a default, never installed as one.
# usage: bash port/gswb/sess_gswb.sh CRRRRRWG
cd "$(dirname "$0")/../.."
G2="$PWD"; O=port/cpu2ab; GS=port/gpucut
source port/hw/console_lock.sh
L=port/switch/console.lock
source port/hw/cur_default.sh
CAPSD=switch/gow2/gswb1.gswb; U=${U:-update_gpucut1}; FAKE_US=${FAKE_US:-500}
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
lock_take "$L" "perf-gpucut $(date '+%Y-%m-%d %H:%M') (GS chain bench $*)" >/dev/null || { echo "lock taken by someone else at go time"; exit 1; }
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
BASE="GOW_DK_GPU_TIME=1 GOW_PWR_LOG=1 GOW_THERM_STOP_C=48"
n=$(ls -d $GS/g[0-9][0-9]_*/ 2>/dev/null | wc -l)
chg() { bash port/clk1/bot.sh cmd charge | tr -d '\r\n '; }
one() { # <C|R|W|G>
  local k=$1 xe ph o rd
  case $k in
    B) ph=Tp; xe="$BASE GOW_GSW_REPLAY=sdmc:/$CAPSD GOW_GSW_REPLAY_K=${REP_K:-15} GOW_GSW_HASH=1${RXENV:+ $RXENV}" ;;
    A) ph=Tp; xe="$BASE GOW_GSW_REPLAY=sdmc:/$CAPSD GOW_GSW_REPLAY_K=${REP_K:-15} GOW_GSW_HASH=1 GOW_GPU_CUT_ATNEVER=1${RXENV:+ $RXENV}" ;;
    K) ph=Tp; xe="$BASE GOW_GSW_REPLAY=sdmc:/$CAPSD GOW_GSW_REPLAY_K=${REP_K:-15} GOW_GSW_HASH=1 GOW_GPU_CUT_KEYS=1${RXENV:+ $RXENV}" ;;
    T) ph=Tp; xe="$BASE GOW_GSW_REPLAY=sdmc:/$CAPSD GOW_GSW_REPLAY_K=${REP_K:-15} GOW_GSW_HASH=1 GOW_GPU_CUT_TILEBAR=${TILE:-2}${RXENV:+ $RXENV}" ;;
    G) ph=Tp; xe="$BASE GOW_GSW_REPLAY=sdmc:/$CAPSD GOW_GSW_REPLAY_K=${REP_K:-15} GOW_GSW_HASH=1 GOW_GPU_CUT_ATNEVER=1 GOW_GPU_CUT_KEYS=1 GOW_GPU_CUT_TILEBAR=${TILE:-2}${RXENV:+ $RXENV}" ;;
    L) ph=Tp; xe="$BASE GOW_GSW_REPLAY=sdmc:/$CAPSD GOW_GSW_REPLAY_K=${REP_K:-15} GOW_GSW_HASH=1 GOW_GS_SETUP_STAGE=1${RXENV:+ $RXENV}" ;;
    X) ph=Tp; xe="$BASE GOW_GSW_REPLAY=sdmc:/$CAPSD GOW_GSW_REPLAY_K=${REP_K:-15} GOW_GSW_HASH=1 GOW_GPU_CUT_ATNEVER=1 GOW_GPU_CUT_KEYS=1 GOW_GPU_CUT_TILEBAR=${TILE:-2} GOW_GS_SETUP_STAGE=1${RXENV:+ $RXENV}" ;;
    b) ph=3; xe="$BASE GOW_PAD_P1_ONLY=1 GOW_WARP=SPIR38 GOW_WARP_STAY=600${RXENV:+ $RXENV}" ;;
    g) ph=3; xe="$BASE GOW_PAD_P1_ONLY=1 GOW_WARP=SPIR38 GOW_WARP_STAY=600 GOW_GPU_CUT_ATNEVER=1 GOW_GPU_CUT_KEYS=1 GOW_GPU_CUT_TILEBAR=${TILE:-2}${RXENV:+ $RXENV}" ;;
    x) ph=3; xe="$BASE GOW_PAD_P1_ONLY=1 GOW_WARP=SPIR38 GOW_WARP_STAY=600 GOW_GPU_CUT_ATNEVER=1 GOW_GPU_CUT_KEYS=1 GOW_GPU_CUT_TILEBAR=${TILE:-2} GOW_GS_SETUP_STAGE=1${RXENV:+ $RXENV}" ;;
    *) echo "bad run $k"; exit 2 ;;
  esac
  [ $(( $(date +%s) - s0 + 600 )) -le "${CAP:-14400}" ] || { echo "$(date +%T) skip $k: hold cap"; return 1; }
  [ -f $O/stop.req ] && { echo "$(date +%T) stop.req: skip $k"; return 1; }
  local cdl; cdl=$(grep '^CURRENT_DEFAULT:' docs/status.md | head -1)
  [[ "$cdl" == "CURRENT_DEFAULT: $DEFN main_md5=$DEFM"* ]] || { echo "CURRENT_DEFAULT changed: ${cdl:0:80}"; exit 1; }
  local ti; ti=$(bash port/clk1/bot.sh title | tr -d '\r\n ')
  case "$ti" in ''|0|0000000000000000) bash port/clk1/bot.sh click HOME; sleep 2 ;;
    *) echo "$(date +%T) a title is running before run $k (user?): stopping, console left as is"; exit 5 ;; esac
  local c0 ts0; c0=$(chg); ts0=$(date +%s)
  [ -n "$c0" ] && [ "$c0" -lt 20 ] 2>/dev/null && { echo "battery $c0 % < 20: stopping"; exit 1; }
  if [ $ph != 3 ] && ! Fg ls switch/gow2 2>/dev/null | grep -q "${CAPSD##*/}"; then # (the local copy back on the SD for the replays)
    [ -s port/gswb/cap/con_spir38.gswb ] || { echo "no local capture: stopping"; exit 1; }
    cp port/gswb/cap/con_spir38.gswb port/gswb/cap/${CAPSD##*/}; Fg put "$G2/port/gswb/cap/${CAPSD##*/}" ${CAPSD%/*} >/dev/null; rm -f port/gswb/cap/${CAPSD##*/}
    Fg ls switch/gow2 2>/dev/null | grep -q "${CAPSD##*/}" && echo "capture put on the SD" || { echo "capture upload failed: stopping"; exit 1; }
  fi
  n=$((n + 1)); o=$(printf 'g%02d_%s' $n "$k")
  echo "$(date +%T) run $o ($U phase $ph, env '$xe') battery $c0 %"
  if [ $ph = 3 ]; then UPD=$U LOAD_STAY=150 MIG_SRC="$G2/port/pcsx2cmp/cards/rhodes.ps2" STAY_CMD="$G2/port/bench1/bench_stay.sh" PLAY_SECS=${PLAY_SECS:-230} \
      bash $O/runcon_walk.sh "../gpucut/$o" 3 "$xe"
  else UPD=$U PROBE_S=${PROBE_S:-120} ACCEPT_MIN_T=0 bash $O/runcon_walk.sh "../gpucut/$o" Tp "$xe"; fi
  echo "run time $(( $(date +%s) - ts0 )) s" | tee -a "$GS/$o.log"
  grep -E "^(installed|ACCEPT|LOADCHK|readback|restored|DEFAULT|exit|STORE|launch check|LAUNCH CHECK|save path)" "$GS/$o.log"
  grep -q "readback md5 $DEFM default $DEFM" "$GS/$o.log" || { echo "RESTORE NOT CONFIRMED in $o: stopping"; exit 1; }
  grep -q "LAUNCH CHECK FAIL" "$GS/$o.log" && { echo "LAUNCH CHECK FAILED in $o: stopping (default restored)"; exit 1; }
  rd=$(ls -d $GS/$o/run* 2>/dev/null | head -1)
  [ -n "$rd" ] && [ -s "$rd/log.txt" ] || { echo "INVALID $o: no log"; return 1; }
  grep -a -h -E "^\[switch\] mode .*clocks" "$rd/log.txt" | head -1
  grep -a -E "^\[gsw-(cap|rep)\]|gow2-warp\]|game state 9 -> 11" "$rd/log.txt" | tee "$GS/$o.gsw" | cut -c1-330
  grep -a -E "^\[gpu-(img|cut)\]" "$rd/log.txt" > "$GS/$o.img"; grep -a "^\[gpu-cut\]" "$GS/$o.img" | sort | uniq -c | head -8; echo "gpu-img lines $(grep -ac "^\[gpu-img\]" "$GS/$o.img")"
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
