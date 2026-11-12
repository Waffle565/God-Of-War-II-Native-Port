#!/bin/bash
# gow2-hw4: install the CURRENT_DEFAULT line's update on the console (run from the GoW1 repo root: tools/switch_lib.sh).
# Lock, put main + main.npdm, read back, compare with main_md5; on a mismatch put it again once and say so.
set -u
G2="/c/Users/lovas/Claude/God Of War II"
LOCK="$G2/port/switch/console.lock"
EX=atmosphere/contents/0100D0D0600C0000/exefs
line=$(grep "^CURRENT_DEFAULT:" "$G2/docs/status.md" | head -1)
name=$(echo "$line" | sed "s/^CURRENT_DEFAULT: *//; s/ .*//"); want=$(echo "$line" | sed "s/.*main_md5=//; s/ .*//")
D="$G2/port/switch/out/$name/$EX"
[ "$(md5sum "$D/main" | cut -d' ' -f1)" = "$want" ] || { echo "local $name main != $want: stop"; exit 1; }
[ -f "$LOCK" ] && { echo "console locked: $(cat "$LOCK")"; exit 1; }
echo "gow2-hw4 $(date '+%Y-%m-%d %H:%M') (install default $name)" > "$LOCK"
trap 'rm -f "$LOCK"' EXIT INT TERM
source tools/switch_lib.sh
sw_transfer
R=$(mktemp -d)
for try in 1 2; do
  F put "$D/main" $EX >/dev/null; F put "$D/main.npdm" $EX >/dev/null
  F get $EX/main "$R/rb" >/dev/null; F get $EX/main.npdm "$R/rbn" >/dev/null
  got=$(md5sum "$R/rb" | cut -d' ' -f1); gotn=$(md5sum "$R/rbn" | cut -d' ' -f1); wantn=$(md5sum "$D/main.npdm" | cut -d' ' -f1)
  echo "try $try: main $got (want $want), npdm $gotn (want $wantn)"
  [ "$got" = "$want" ] && [ "$gotn" = "$wantn" ] && { echo "installed $name"; rm -rf "$R"; exit 0; }
done
rm -rf "$R"; echo "READ-BACK MISMATCH: console state unknown, tell the coordinator"; exit 1
