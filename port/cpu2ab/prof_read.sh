#!/bin/bash
# sw-cpu2ab: READ-ONLY copy of GoW 1's switch/gow/prof_fight.txt (save_one.py: LIST / MDTM / RETR, one file per
# connection, read twice) to port/cpu2ab/prof_read/ for a look at its origin; the file stays on the SD. Lock held.
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L="$PWD/port/switch/console.lock"
lock_take "$L" "sw-cpu2ab $(date '+%Y-%m-%d %H:%M') (read-only prof_fight.txt)" >/dev/null || { echo "lock not taken: $(cat "$L")"; exit 1; }
trap 'lock_release "$L"' EXIT
RED="$PWD/port/hw/redact_run.py"; SO="$PWD/port/cpu2ab/save_one.py"; D="$PWD/port/cpu2ab/prof_read"
cd "/c/Users/lovas/Claude/God Of War"
python -I -u "$SO" switch/gow "$D" 'prof_fight.txt' 2>&1 | python -I -u "$RED"; echo "prof read exit ${PIPESTATUS[0]}"
