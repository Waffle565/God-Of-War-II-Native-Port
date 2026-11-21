#!/bin/bash
# gow2-iopn interactive console steps (run from the GoW1 repo root): setup <update> <dir> <card file> | restore <dir>
# setup: lock, install the test update, gow2.pnach, env.txt (debug state log, card copy), launch the game (handheld).
# restore: close the game, default update back (md5 read back), test files deleted, lock removed.
set -u
G2="/c/Users/lovas/Claude/God Of War II"
LOCK="$G2/port/switch/console.lock"
EX=atmosphere/contents/0100D0D0600C0000/exefs
DEF="$G2/port/switch/out/${DEFAULT_UPDATE:-update_ee2}/$EX"
CARD=switch/gow2/iopn_test.mcd
source tools/switch_lib.sh
GAME_TID=0100D0D0600C0000
cmd=$1; R=$3
mkdir -p "$R"
case $cmd in
setup)
  [ -f "$LOCK" ] && { echo "console locked: $(cat "$LOCK")"; exit 1; }
  echo "gow2-iopn $(date '+%Y-%m-%d %H:%M') ($2, interactive)" > "$LOCK"
  sw_transfer
  U="$G2/port/switch/out/$2/$EX"
  F put "$U/main" $EX >/dev/null && F put "$U/main.npdm" $EX >/dev/null || exit 1
  F put "$G2/port/switch/logs/gpu4/gow2.pnach" switch/gow2 >/dev/null || exit 1
  cp "$4" "$R/iopn_test.mcd"; F put "$R/iopn_test.mcd" switch/gow2 >/dev/null || exit 1
  printf '%s\n' GOW_EMC_MHZ=max GOW_GPU_MHZ=max GOW_PERF_DIAG=1 GOW_PNACH=sdmc:/switch/gow2/gow2.pnach \
    "GOW_PNACH_SECTIONS=Skip Cutscenes" "GOW_MC0=sdmc:/$CARD" PS2X_IOP_NATIVE_STATS=1 GOW_AUDIO_STATS=1 GOW_DEBUG_SAVE=9999 > "$R/env.txt"
  sw_ready "$R"; F put "$R/env.txt" switch/gow2 >/dev/null || exit 1
  B pad pro >/dev/null
  sw_launch "$R" || exit 1
  B pad pro >/dev/null
  echo "launched" ;;
restore)
  sw_transfer >/dev/null
  t=$(B title); [ "$t" = $GAME_TID ] && sw_home_close "$R"
  sleep 2
  F get switch/gow2/log.txt "$R/log.txt" >/dev/null
  F get $CARD "$R/card_after.mcd" >/dev/null 2>&1
  F put "$DEF/main" $EX >/dev/null; F put "$DEF/main.npdm" $EX >/dev/null
  F get $EX/main "$R/readback_main" >/dev/null
  echo "readback md5 $(md5sum "$R/readback_main" | cut -d' ' -f1) default $(md5sum "$DEF/main" | cut -d' ' -f1)"
  rm -f "$R/readback_main"
  F rm switch/gow2/env.txt >/dev/null 2>&1; F rm switch/gow2/gow2.pnach >/dev/null 2>&1
  F rm $CARD >/dev/null 2>&1; F rm $CARD.bak >/dev/null 2>&1
  F ls switch/gow2 > "$R/final_ls.txt" 2>&1
  rm -f "$LOCK"
  echo "restored" ;;
esac
