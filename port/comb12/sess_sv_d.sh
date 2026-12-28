#!/bin/bash
# comb12 (2026-12-28): port/c11d/sess_sv_d.sh for the INSTALLED default update_comb12 (no flag env: the defaults, 196 shaders), same test card in claude's folder. c11d: copy of port/comb11/sess_sv11.sh.
# perf-comb11 (2026-12-28): save / quit / reopen / load x3 on update_comb11 + its four flags, as r46 (docs/fullcheck.md)
# did for the default, but as a TEST package (installed by console_hw_walk.sh, default restored + read back at the end)
# and on claude's TEST card only: CARD_PATH = switch/gow2/users/<claude uid>/hw_test.mcd (store hw_test.saves next to
# it), never play.mcd / a user's folder. Phases "1b 2 1b 2 1b 2": each 1b = a fresh hw_test copy, New Game, debug save
# (GOW_DEBUG_SAVE=60) into slot 2 by the guest pad script, short fight, close; each 2 = reopen, Load (LOAD2_MOVES=0: the
# menu opens on the newest save, r45), gameplay, close. Check: LOADCHK ok x3 and the data01.bin fnv written in each 1b
# = the fnv read in the next 2 (GOW_MC2_TRACE). Then save_verify (EXIT trap) and the post_check read-back.
# usage: bash port/comb11/sess_sv11.sh > port/comb11/sess_sv11.out 2>&1
cd "$(dirname "$0")/../.." || exit 1
source port/hw/console_lock.sh
source port/hw/cur_default.sh
L=port/switch/console.lock; O=port/cpu2ab; C=port/comb11
UIDD=$(grep -a '^GOW_MC0=' $O/r54_w_X/run3/env.txt | sed 's#.*/switch/gow2/users/##; s#/.*##'); [ ${#UIDD} = 32 ] || { echo "claude uid not found"; exit 1; }
t0=$(date +%s); el() { echo $(( $(date +%s) - t0 )); }
free0=-1; last=""
while :; do
  [ "$(el)" -ge "${MAXW:-3600}" ] && { echo "$(date +%T) QUEUE TIMEOUT after $(el) s: not started"; exit 1; }
  h=$(cut -d' ' -f1 "$L" 2>/dev/null)
  [ "$h" != "$last" ] && echo "$(date +%T) holder ${h:-none}"; last=$h
  if [ -z "$h" ]; then [ $free0 -lt 0 ] && free0=$(el); else free0=-1; fi
  [ $free0 -ge 0 ] && [ $(( $(el) - free0 )) -ge 60 ] && { echo "$(date +%T) lock free 60 s: go"; break; }
  sleep 30
done
lock_take "$L" "comb12 $(date '+%Y-%m-%d %H:%M') (save/load x3 update_comb12)" >/dev/null || { echo "lock taken by someone else at go time"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
trap 'NOLOCK=1 bash $O/save_verify.sh || echo "USER SAVES: read-back failed or changed: STOP"; lock_release "$L"' EXIT
trap 'exit 1' TERM INT
[ -f $O/stop.req ] && { echo "stop.req present: not started"; exit 1; }
cdl=$(grep '^CURRENT_DEFAULT:' docs/status.md | head -1)
[[ "$cdl" == "CURRENT_DEFAULT: update_comb12 main_md5=$(cut -c1-32 port/comb12/update_comb12.md5 | head -1)"* ]] || { echo "CURRENT_DEFAULT not comb12: ${cdl:0:80}"; exit 1; }
ti=$(bash port/clk1/bot.sh title | tr -d '\r\n ')
case "$ti" in ''|0|0000000000000000) bash port/clk1/bot.sh click HOME; sleep 2 ;;
  *) echo "$(date +%T) a title is running (user?): stopping, console left as is"; exit 1 ;; esac
c0=$(bash port/clk1/bot.sh cmd charge | tr -d '\r\n ')
[ -n "$c0" ] && [ "$c0" -lt 20 ] 2>/dev/null && { echo "battery $c0 % < 20: stopping"; exit 1; }
n=$(ls -d $O/r[0-9][0-9]_*/ 2>/dev/null | wc -l); o=$(printf 'r%02d_sv_Z' $((n + 1)))
XE="GOW_DK_GPU_TIME=1 GOW_PWR_LOG=1 GOW_THERM_STOP_C=48"
echo "$(date +%T) run $o (update_comb12 phases 1b 2 x3, claude test card) battery $c0 %"
UPD=update_comb12 EXPECT_SHADERS=196 CLOCK_ENV= STAY_CMD= PB_TAIL=20 LOAD_STAY=20 LOAD2_MOVES=0 \
  CARD_PATH=switch/gow2/users/$UIDD/hw_test.mcd MIG_PATH=switch/gow2/users/$UIDD/hw_mig.mcd \
  bash $O/runcon_walk.sh "$o" "1b 2 1b 2 1b 2" "$XE"
echo "run done $(date +%T)"
grep -E "^(installed|ACCEPT|LOADCHK|readback|restored|build check|LAUNCH CHECK|exit)" "$O/$o.log"
grep -q "readback md5 $DEFM default $DEFM" "$O/$o.log" || { echo "RESTORE NOT CONFIRMED: STOP"; exit 1; }
grep -q "LAUNCH CHECK FAIL" "$O/$o.log" && { echo "LAUNCH CHECK FAILED: STOP"; exit 1; }
python -I $C/svcheck.py "$O/$o"
echo SV_DONE
