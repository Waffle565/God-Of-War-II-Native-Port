#!/bin/bash
# gow2-gpu4 console runs (run from the GoW1 repo root): install a test update, fight runs with the given env folders,
# then restore: update_ee2 back (read back by md5), test env.txt + gow2.pnach deleted, console lock removed.
# usage: bench.sh <update name> <run>:<env dir> ...      e.g. bench.sh update_gpu4a chk1:envchk ab1:envab
set -u
G2="/c/Users/lovas/Claude/God Of War II"
R="$G2/port/switch/logs/gpu4"
LOCK="$G2/port/switch/console.lock"
EX=atmosphere/contents/0100D0D0600C0000/exefs
DEF="$G2/port/switch/out/update_ee2/$EX"
source tools/switch_lib.sh
GAME_TID=0100D0D0600C0000
[ -f "$LOCK" ] && { echo "console locked: $(cat "$LOCK")"; exit 1; }
echo "gow2-gpu4 $(date '+%Y-%m-%d %H:%M') ($1 runs)" > "$LOCK"
restore() {
  trap - EXIT INT TERM
  sw_transfer >/dev/null
  t=$(B title); [ "$t" = $GAME_TID ] && sw_home_close "$R"
  F put "$DEF/main" $EX >/dev/null; F put "$DEF/main.npdm" $EX >/dev/null
  F get $EX/main "$R/readback_main" >/dev/null
  echo "readback md5 $(md5sum "$R/readback_main" | cut -d' ' -f1) default $(md5sum "$DEF/main" | cut -d' ' -f1)"
  rm -f "$R/readback_main"
  F rm switch/gow2/env.txt >/dev/null 2>&1; F rm switch/gow2/gow2.pnach >/dev/null 2>&1
  F ls switch/gow2 > "$R/final_ls.txt" 2>&1
  rm -f "$LOCK"
  echo "restored"
}
trap restore EXIT INT TERM
sw_transfer
U="$G2/port/switch/out/$1/$EX"; shift
F put "$U/main" $EX >/dev/null || exit 1
F put "$U/main.npdm" $EX >/dev/null || exit 1
F put "$R/gow2.pnach" switch/gow2 >/dev/null || exit 1
for rp in "$@"; do
  run=${rp%%:*}; envd=${rp#*:}
  echo "== $run ($envd) $(date +%T)"
  bash "$G2/tools/switch/g2run.sh" "$R/$run" "$R/$envd/env.txt" 75 ${FSECS:-300}
done
