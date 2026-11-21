#!/bin/bash
# gow2-iopn9: after a console run whose restore found no transfer: delete the test files (env.txt, gow2.pnach, test
# card) and install <update> (the default in docs/status.md, or the new one), md5 read back. Run from the GoW1 repo root.
set -u
G2="/c/Users/lovas/Claude/God Of War II"
LOCK="$G2/port/switch/console.lock"
EX=atmosphere/contents/0100D0D0600C0000/exefs
U="$G2/port/switch/out/$1/$EX"
source tools/switch_lib.sh
GAME_TID=0100D0D0600C0000
[ -f "$LOCK" ] && { echo "console locked: $(cat "$LOCK")"; exit 1; }
echo "gow2-iopn9 $(date '+%Y-%m-%d %H:%M') (cleanup + install $1)" > "$LOCK"
trap 'rm -f "$LOCK"' EXIT INT TERM
sw_transfer || exit 1
t=$(B title); [ "$t" = $GAME_TID ] && sw_home_close "$G2/port/iopn9"
F rm switch/gow2/env.txt >/dev/null 2>&1; F rm switch/gow2/gow2.pnach >/dev/null 2>&1
F rm switch/gow2/iopn_test.mcd >/dev/null 2>&1; F rm switch/gow2/iopn_test.mcd.bak >/dev/null 2>&1
F put "$U/main" $EX >/dev/null && F put "$U/main.npdm" $EX >/dev/null || { echo "put failed"; exit 1; }
F get $EX/main "$G2/port/iopn9/rb_main" >/dev/null
F get $EX/main.npdm "$G2/port/iopn9/rb_npdm" >/dev/null
echo "readback main $(md5sum "$G2/port/iopn9/rb_main" | cut -d' ' -f1) want $(md5sum "$U/main" | cut -d' ' -f1)"
echo "readback npdm $(md5sum "$G2/port/iopn9/rb_npdm" | cut -d' ' -f1) want $(md5sum "$U/main.npdm" | cut -d' ' -f1)"
rm -f "$G2/port/iopn9/rb_main" "$G2/port/iopn9/rb_npdm"
F ls switch/gow2
