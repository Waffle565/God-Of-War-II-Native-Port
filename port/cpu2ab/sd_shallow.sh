#!/bin/bash
# sw-cpu2ab (2026-12-25): the SD report, shallow (one LIST per folder, no recursive sizes), unbuffered, lock held.
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L="$PWD/port/switch/console.lock"
lock_take "$L" "sw-cpu2ab $(date '+%Y-%m-%d %H:%M') (read-only SD report)" >/dev/null || { echo "lock not taken: $(cat "$L")"; exit 1; }
trap 'lock_release "$L"' EXIT
RED="$PWD/port/hw/redact_run.py"; SR="$PWD/port/cpu2ab/sd_report.py"
cd "/c/Users/lovas/Claude/God Of War"
python -I -u "$SR" ${SD_DIRS:--/ -switch -switch/gow -switch/gow2 -switch/gow2/users -switch/.overlays -SaltySD -SaltySD/plugins -config -config/sys-clk -atmosphere +atmosphere/contents} 2>&1 | python -I -u "$RED"
echo "sd report exit ${PIPESTATUS[0]}"
