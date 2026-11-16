#!/bin/bash
# gow2-gpu11: put the home menu back into the state the console scripts expect (GoW II the first tile, the cursor on it):
# close whatever runs, start the installed game once (default, no env.txt / test files are put) and close it again.
# Takes port/switch/console.lock; output redacted. usage: fixmenu.sh <shots dir>
set -u
G2="/c/Users/lovas/Claude/God Of War II"
S=$1
LOCK="$G2/port/switch/console.lock"
cd "/c/Users/lovas/Claude/God Of War" || exit 1
RED="$G2/port/hw/redact_run.py"
exec > >(python -I "$RED") 2>&1
[ -f "$LOCK" ] && { echo "console locked: $(cat "$LOCK")"; exit 1; }
echo "gow2-gpu11 $(date '+%Y-%m-%d %H:%M') (home menu fix)" > "$LOCK"
trap 'rm -f "$LOCK"' EXIT INT TERM
export TRANSFER=ftp
source tools/switch_lib.sh
B() { for k in 1 2 3; do timeout 60 python -I "$RED" python -I tools/switch_bot.py "$@" 2>/dev/null && return 0; sleep 3; done; return 1; }
GAME_TID=0100D0D0600C0000
mkdir -p "$S"
sw_transfer
echo "running: $(B title)"
sw_ready "$S"
echo "closed: $SW_CLOSED"
sw_launch "$S" && echo "game started" || echo "launch failed"
B pad pro >/dev/null
sleep 20
sw_close "$S"
sleep 2
B shot "$S/after.jpg" >/dev/null
echo "running after: $(B title)"
