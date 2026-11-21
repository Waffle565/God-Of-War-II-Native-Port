#!/bin/bash
# gow2-iopn console session (run from the GoW1 repo root): install a test update, run 1 = New Game + debug save into
# slot 2 of a test card copy + fight; run 2 = boot, Load (slot 2) + gameplay. Then restore: default update back
# (read back by md5), test env.txt / gow2.pnach / test card deleted, console lock removed. Handheld.
# usage: console.sh <update name> <out dir>
set -u
G2="/c/Users/lovas/Claude/God Of War II"
UPD=$1; R=$2
LOCK="$G2/port/switch/console.lock"
EX=atmosphere/contents/0100D0D0600C0000/exefs
DEF="$G2/port/switch/out/${DEFAULT_UPDATE:-update_ee2}/$EX"
CARD=switch/gow2/iopn_test.mcd
source tools/switch_lib.sh
GAME_TID=0100D0D0600C0000
mkdir -p "$R"
[ -f "$LOCK" ] && { echo "console locked: $(cat "$LOCK")"; exit 1; }
echo "gow2-iopn $(date '+%Y-%m-%d %H:%M') ($UPD)" > "$LOCK"
restore() {
  trap - EXIT INT TERM
  sw_transfer >/dev/null
  t=$(B title); [ "$t" = $GAME_TID ] && sw_home_close "$R"
  F get $CARD "$R/card_after.mcd" >/dev/null 2>&1
  F put "$DEF/main" $EX >/dev/null; F put "$DEF/main.npdm" $EX >/dev/null
  F get $EX/main "$R/readback_main" >/dev/null
  echo "readback md5 $(md5sum "$R/readback_main" | cut -d' ' -f1) default $(md5sum "$DEF/main" | cut -d' ' -f1)"
  rm -f "$R/readback_main"
  F rm switch/gow2/env.txt >/dev/null 2>&1; F rm switch/gow2/gow2.pnach >/dev/null 2>&1; F rm $CARD >/dev/null 2>&1; F rm $CARD.bak >/dev/null 2>&1
  F ls switch/gow2 > "$R/final_ls.txt" 2>&1
  rm -f "$LOCK"
  echo "restored"
}
trap restore EXIT INT TERM
sw_transfer
U="$G2/port/switch/out/$UPD/$EX"
F put "$U/main" $EX >/dev/null || exit 1
F put "$U/main.npdm" $EX >/dev/null || exit 1
F put "$G2/port/switch/logs/gpu4/gow2.pnach" switch/gow2 >/dev/null || exit 1
cp "${CARD_SRC:-$G2/port/iopnat/b3/card.ps2}" "$R/iopn_test.mcd"
F put "$R/iopn_test.mcd" switch/gow2 >/dev/null || exit 1
envf() { # <file> <debug save s>
  printf '%s\n' GOW_EMC_MHZ=max GOW_GPU_MHZ=max GOW_PERF_DIAG=1 GOW_PNACH=sdmc:/switch/gow2/gow2.pnach \
    "GOW_PNACH_SECTIONS=Skip Cutscenes" "GOW_MC0=sdmc:/$CARD" PS2X_IOP_NATIVE_STATS=1 GOW_AUDIO_STATS=1 \
    "GOW_DEBUG_SAVE=$2" ${EXTRA_ENV:-} > "$1"
}
# ---- run 1: New Game, debug save into slot 2, fight
if [ "${PHASE:-1}" = 1 ]; then
S="$R/run1"; mkdir -p "$S"; envf "$S/env.txt" 60
sw_ready "$S"; F put "$S/env.txt" switch/gow2 >/dev/null || exit 1
B pad pro >/dev/null
sw_launch "$S" || exit 1
B pad pro >/dev/null
t0=$(date +%s)
while [ $(( $(date +%s) - t0 )) -lt 50 ]; do B click A >/dev/null; sleep 5; done   # New Game, Spartan, into gameplay
sleep $(( 70 - ($(date +%s) - t0) ))                                                # debug save menu at 60 s of game
B shot "$S/save_1.jpg" >/dev/null; B click A >/dev/null; sleep 6                   # "save the game?" Yes
B shot "$S/save_2.jpg" >/dev/null; B click DRIGHT >/dev/null; sleep 2             # slot 2 (slot 1 = the PC save)
B shot "$S/save_3.jpg" >/dev/null; B click A >/dev/null; sleep 10                 # write
B shot "$S/save_4.jpg" >/dev/null; B click A >/dev/null; sleep 4
B shot "$S/save_5.jpg" >/dev/null; B click A >/dev/null; sleep 4
t0=$(date +%s); k=0
while [ $(( $(date +%s) - t0 )) -lt ${FSECS:-120} ]; do
  k=$((k+1)); case $((k % 6)) in 0) B click A >/dev/null ;; 1|3) B click Y >/dev/null ;; *) B click X >/dev/null ;; esac; sleep 1
done
B shot "$S/fight_end.jpg" >/dev/null
sw_close "$S"; sleep 2
F get switch/gow2/log.txt "$S/log.txt" >/dev/null || echo "log not pulled"
F get $CARD "$S/card.mcd" >/dev/null || echo "card not pulled"
fi
# ---- run 2: boot, Load slot 2
if [ "${PHASE:-1}" = 2 ]; then
S="$R/run2"; mkdir -p "$S"; envf "$S/env.txt" 9999
sw_ready "$S"; F put "$S/env.txt" switch/gow2 >/dev/null || exit 1
B pad pro >/dev/null
sw_launch "$S" || exit 1
B pad pro >/dev/null
for i in $(seq 1 ${MENU_SHOTS:-8}); do B shot "$S/menu_$i.jpg" >/dev/null; sleep 3; done
B cmd setStick LEFT 0 -0x7FFF >/dev/null; sleep 0.4; B cmd setStick LEFT 0 0 >/dev/null; sleep 1; B shot "$S/load_1.jpg" >/dev/null; B click A >/dev/null; sleep 6   # Load
B shot "$S/load_2.jpg" >/dev/null; B click DRIGHT >/dev/null; sleep 2; B shot "$S/load_3.jpg" >/dev/null
B click A >/dev/null; sleep 20
B shot "$S/load_4.jpg" >/dev/null; B click A >/dev/null; sleep 20
B shot "$S/load_5.jpg" >/dev/null
sw_close "$S"; sleep 2
F get switch/gow2/log.txt "$S/log.txt" >/dev/null || echo "log not pulled"
fi
