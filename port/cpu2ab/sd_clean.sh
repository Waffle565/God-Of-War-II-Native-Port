#!/bin/bash
# sw-cpu2ab (coordinator 2026-12-25): delete OUR leftover test files on the SD, each with a cited origin
# (port/cpu2/README.md "SD leftovers"); nothing else. prof_fight.txt (origin not documented) stays. Lock held.
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh; L="$PWD/port/switch/console.lock"
lock_take "$L" "sw-cpu2ab $(date '+%Y-%m-%d %H:%M') (SD leftovers cleanup)" >/dev/null || { echo "lock not taken"; exit 1; }
trap 'lock_release "$L"' EXIT
RED="$PWD/port/hw/redact_run.py"
cd "/c/Users/lovas/Claude/God Of War"
for f in switch/gow/fight.rec switch/gow/menu.rec switch/gow/vu1ship.rec switch/gow/bench.txt \
         ram_PAND03E.bin ram_ATHN01E.bin ram_ATHN01D.bin ram_ARENA27.bin; do
  for k in 1 2 3; do
    out=$(python -I tools/switch_ftp.py rm "$f" 2>&1 | python -I "$RED"); rc=$?
    echo "rm $f try $k: ${out:-ok}"
    case "$out" in ""|*"removed"*|*"deleted"*) break ;; *"no such file"*) break ;; esac
    sleep 20
  done
done
