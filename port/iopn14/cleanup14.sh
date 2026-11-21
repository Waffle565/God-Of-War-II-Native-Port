#!/bin/bash
# gow2-iopn14: after a restore whose transfer failed: default main read back, test env.txt / pnach / card deleted (run from the GoW1 repo root)
set -u
export TRANSFER=${TRANSFER:-ftp}
G2="/c/Users/lovas/Claude/God Of War II"
LOCK="$G2/port/switch/console.lock"
EX=atmosphere/contents/0100D0D0600C0000/exefs
source tools/switch_lib.sh
GAME_TID=0100D0D0600C0000
[ -f "$LOCK" ] && { echo "console locked: $(cat "$LOCK")"; exit 1; }
echo "gow2-iopn14 $(date '+%Y-%m-%d %H:%M') (cleanup)" > "$LOCK"
trap 'rm -f "$LOCK"' EXIT INT TERM
sw_transfer
t=$(B title); [ "$t" = $GAME_TID ] && sw_home_close "$G2/port/iopn14"
d=$(grep -o "THE console default now: update_[A-Za-z0-9_]*" "$G2/docs/status.md" | tail -1 | sed "s/.*: //")
F get $EX/main "$G2/port/iopn14/rb_main" >/dev/null
echo "installed $(md5sum "$G2/port/iopn14/rb_main" | cut -d' ' -f1) recorded default $d $(md5sum "$G2/port/switch/out/$d/$EX/main" | cut -d' ' -f1)"
rm -f "$G2/port/iopn14/rb_main"
for f in env.txt gow2.pnach iopn_test.mcd iopn_test.mcd.bak; do F rm switch/gow2/$f >/dev/null 2>&1 && echo "removed $f"; done
F ls switch/gow2
