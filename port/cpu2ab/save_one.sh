#!/bin/bash
# sw-cpu2ab (2026-12-25): the GoW 1 part of the read-only save backup, one file per connection (save_one.py), lock held.
# Output streams through redact_run.py in filter mode (unbuffered).
# GoW 1 users/* (+ the old play.mcd) -> GoW1/<T> (SKIP_SAVES=1 skips it), switch/gow env.txt -> gow1-installed/<T>/switch_gow,
# lang/ LIST manifest only (1.2 GB of regenerable game data: 733 files at ~1 file / 30 s over this sys-ftpd = hours).
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L="$PWD/port/switch/console.lock"
lock_take "$L" "sw-cpu2ab $(date '+%Y-%m-%d %H:%M') (read-only GoW1 save copy)" >/dev/null || { echo "lock not taken: $(cat "$L")"; exit 1; }
trap 'lock_release "$L"' EXIT
T=$(date +%Y-%m-%d_%H%M); D="D:/Claude Archive/GoW-Saves-Backup"
RED="$PWD/port/hw/redact_run.py"; SO="$PWD/port/cpu2ab/save_one.py"
cd "/c/Users/lovas/Claude/God Of War"
[ -n "${SKIP_SAVES:-}" ] || python -I -u "$SO" switch/gow "$D/GoW1/$T" 'users,play.mcd' 2>&1 | python -I -u "$RED"; echo "gow1 saves exit ${PIPESTATUS[0]}"
sleep 30
python -I -u "$SO" switch/gow "$D/gow1-installed/$T/switch_gow" 'env.txt' 2>&1 | python -I -u "$RED"; echo "gow1 env exit ${PIPESTATUS[0]}"
sleep 30
LIST_ONLY=1 python -I -u "$SO" switch/gow/lang "$D/gow1-installed/$T/switch_gow_lang_list" 2>&1 | python -I -u "$RED"; echo "gow1 lang list exit ${PIPESTATUS[0]}"
echo SAVE_ONE_DONE
