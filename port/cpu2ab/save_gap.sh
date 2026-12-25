#!/bin/bash
# sw-cpu2ab: the read-only backup in the gap after hold 3 (console lock held; LIST / MDTM / RETR / FEAT / AVBL / STAT only):
# users' saves of GoW1 and GoW II, GoW1's installed exefs + switch/gow env.txt / lang, then the SD report (leftovers, CFW tools)
cd "$(dirname "$0")/../.."
[ -n "${NOWAIT:-}" ] || until grep -q SESS_DONE port/cpu2ab/hold3.out 2>/dev/null; do sleep 5; done
source port/hw/console_lock.sh
L="$PWD/port/switch/console.lock" # absolute: the script cd-s to the GoW1 root below
for k in $(seq 1 30); do lock_take "$L" "sw-cpu2ab $(date '+%Y-%m-%d %H:%M') (read-only save copy)" >/dev/null && break; sleep 2; done
[ -n "${LOCK_TOKEN:-}" ] || { echo "lock not taken"; exit 1; }
trap 'lock_release "$L"' EXIT
T=$(date +%Y-%m-%d_%H%M); D="D:/Claude Archive/GoW-Saves-Backup"
RED="$PWD/port/hw/redact_run.py"; SB="$PWD/port/cpu2ab/save_backup.py"; SR="$PWD/port/cpu2ab/sd_report.py"
cd "/c/Users/lovas/Claude/God Of War" # GoW1 repo root (switch_ftp's credential files)
python -I "$RED" python -I "$SB" switch/gow "$D/GoW1/$T" 'users,play.mcd*'; echo "gow1 saves exit $?"
python -I "$RED" python -I "$SB" switch/gow2/users "$D/GoW2/$T"; echo "gow2 saves exit $?"
python -I "$RED" python -I "$SB" atmosphere/contents/0100D0D0600A0000/exefs "$D/gow1-installed/$T/exefs"; echo "gow1 exefs exit $?"
python -I "$RED" python -I "$SB" switch/gow "$D/gow1-installed/$T/switch_gow" 'env.txt,lang'; echo "gow1 env/lang exit $?"
python -I "$RED" python -I "$SR" -/ -switch switch/gow switch/gow2 +atmosphere/contents switch/.overlays SaltySD SaltySD/plugins config; echo "sd report exit $?"
echo SAVE_GAP_DONE
