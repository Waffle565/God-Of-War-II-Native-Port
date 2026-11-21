#!/bin/bash
# gow2-gstex: install a code-only update as the console's GoW II default (run from the GoW1 repo root), md5 read back.
# usage: install.sh <update name>
set -u
G2="/c/Users/lovas/Claude/God Of War II"
LOCK="$G2/port/switch/console.lock"
EX=atmosphere/contents/0100D0D0600C0000/exefs
U="$G2/port/switch/out/$1/$EX"
source tools/switch_lib.sh
GAME_TID=0100D0D0600C0000
( set -o noclobber; echo "gow2-gstex $(date '+%Y-%m-%d %H:%M') (install $1)" > "$LOCK" ) 2>/dev/null || { echo "console locked: $(cat "$LOCK")"; exit 1; }
trap 'rm -f "$LOCK"' EXIT INT TERM
sw_transfer
t=$(B title); [ "$t" = $GAME_TID ] && sw_home_close "$G2/port/switch/logs/gstex"
F put "$U/main" $EX >/dev/null && F put "$U/main.npdm" $EX >/dev/null || { echo "put failed"; exit 1; }
F get $EX/main "$G2/port/switch/logs/gstex/rb_main" >/dev/null
F get $EX/main.npdm "$G2/port/switch/logs/gstex/rb_npdm" >/dev/null
echo "readback main $(md5sum "$G2/port/switch/logs/gstex/rb_main" | cut -d' ' -f1) want $(md5sum "$U/main" | cut -d' ' -f1)"
echo "readback npdm $(md5sum "$G2/port/switch/logs/gstex/rb_npdm" | cut -d' ' -f1) want $(md5sum "$U/main.npdm" | cut -d' ' -f1)"
rm -f "$G2/port/switch/logs/gstex/rb_main" "$G2/port/switch/logs/gstex/rb_npdm"
F ls switch/gow2
