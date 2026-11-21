#!/bin/bash
# gow2-iopn14: read back the console's installed GoW II main and compare with the default recorded in docs/status.md (run from the GoW1 repo root)
set -u
export TRANSFER=${TRANSFER:-ftp}
G2="/c/Users/lovas/Claude/God Of War II"
LOCK="$G2/port/switch/console.lock"
EX=atmosphere/contents/0100D0D0600C0000/exefs
source tools/switch_lib.sh
[ -f "$LOCK" ] && { echo "console locked: $(cat "$LOCK")"; exit 1; }
echo "gow2-iopn14 $(date '+%Y-%m-%d %H:%M') (check default)" > "$LOCK"
trap 'rm -f "$LOCK"' EXIT INT TERM
d=$(grep -o "THE console default now: update_[A-Za-z0-9_]*" "$G2/docs/status.md" | tail -1 | sed "s/.*: //")
sw_transfer >/dev/null
F get $EX/main "$G2/port/iopn14/rb_main" >/dev/null
echo "installed $(md5sum "$G2/port/iopn14/rb_main" | cut -d' ' -f1) recorded default $d $(md5sum "$G2/port/switch/out/$d/$EX/main" | cut -d' ' -f1)"
rm -f "$G2/port/iopn14/rb_main"
