#!/bin/bash
# perf-comb11 (2026-12-27, user's yes): after the held-L fault: every bot button released, then ONE short launch of the
# INSTALLED default as it is (phase K: no install, test card path in claude's folder, no keys, title menu ~60 s), build
# check on its log (shaders, mc2 native store), default read back, both games' user saves read back.
cd "$(dirname "$0")/../.."; G2="$PWD"; O=port/cpu2ab
source port/hw/console_lock.sh; L=port/switch/console.lock; source port/hw/cur_default.sh
UIDD=$(grep -a '^GOW_MC0=' $O/r54_w_X/run3/env.txt | sed 's#.*/switch/gow2/users/##; s#/.*##'); [ ${#UIDD} = 32 ] || exit 1
export MIG_PATH=switch/gow2/users/$UIDD/hw_mig.mcd CARD_PATH=switch/gow2/users/$UIDD/hw_test.mcd CLOCK_ENV=""
lock_take "$L" "perf-comb11 $(date '+%Y-%m-%d %H:%M') (default verify launch)" >/dev/null || { echo "lock busy"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"; trap 'NOLOCK=1 bash $O/save_verify.sh || echo "USER SAVES: read-back failed or changed: STOP"; lock_release "$L"' EXIT
ti=$(bash port/clk1/bot.sh title | tr -d '\r\n ')
case "$ti" in ''|0|0000000000000000) ;; *) echo "a title is running (user?): stop, nothing touched"; exit 5 ;; esac
bash port/clk1/bot.sh release
o=v01_K; GS=port/comb11/runs
UPD=$DEFN STAY_CMD="$G2/port/comb11/idle_stay.sh" bash $O/runcon_walk.sh "../comb11/runs/$o" K ""
grep -E "^(installed|launch check|LAUNCH CHECK|save path|build check|readback|restored|exit)" $GS/$o.log
rd=$(ls -d $GS/$o/run* | head -1)
grep -a -m3 -E "deko3d renderer|\[mc2\] native save store|\[gow2-hw\] direct" "$rd/log.txt" | cut -c1-120
grep -q "readback md5 $DEFM default $DEFM" $GS/$o.log && echo "DEFAULT READ BACK OK" || echo "DEFAULT READBACK NOT CONFIRMED"
echo VERIFY_DONE
