#!/bin/bash
# gow2-clip: put the default update back (the console's restore failed over WLAN), test files removed, md5 read back.
# usage (from the GoW1 repo root): restore.sh <default update name> <out dir>
set -u
G2="/c/Users/lovas/Claude/God Of War II"
LOCK="$G2/port/switch/console.lock"
EX=atmosphere/contents/0100D0D0600C0000/exefs
DEF="$G2/port/switch/out/$1/$EX"; R=$2; mkdir -p "$R"
CARD=switch/gow2/clip_test.mcd
source tools/switch_lib.sh
GAME_TID=0100D0D0600C0000
[ -f "$LOCK" ] && { echo "console locked: $(cat "$LOCK")"; exit 1; }
echo "gow2-clip $(date '+%Y-%m-%d %H:%M') (restore $1)" > "$LOCK"
trap 'rm -f "$LOCK"' EXIT INT TERM
TRANSFER=ftp sw_transfer
t=$(B title); echo "title: $t"; [ "$t" = $GAME_TID ] && sw_home_close "$R"
F put "$DEF/main" $EX >/dev/null && F put "$DEF/main.npdm" $EX >/dev/null || { echo "put failed"; exit 1; }
F get $EX/main "$R/rb_main" >/dev/null
echo "readback md5 $(md5sum "$R/rb_main" | cut -d' ' -f1) default $(md5sum "$DEF/main" | cut -d' ' -f1)"
rm -f "$R/rb_main"
F rm switch/gow2/env.txt >/dev/null 2>&1; F rm switch/gow2/gow2.pnach >/dev/null 2>&1; F rm $CARD >/dev/null 2>&1; F rm $CARD.bak >/dev/null 2>&1
F ls switch/gow2 > "$R/final_ls.txt" 2>&1
echo restored
