#!/bin/bash
# gpu-dk: fetch (and remove) sdmc:/switch/gow2/dk_debug.txt (gs_dk.cpp dkFileLog) + log.txt / log_prev.txt into <out dir>, under the console lock
# usage: dkfetch.sh <absolute out dir>
G2="/c/Users/lovas/Claude/God Of War II"
cd "/c/Users/lovas/Claude/God Of War" || exit 1
source "$G2/port/hw/console_lock.sh"
lock_take "$G2/port/switch/console.lock" "gpu-dk $(date '+%F %H:%M') (dk_debug fetch)" || exit 1
F() { timeout 120 python -I "$G2/port/hw/redact_run.py" python -I tools/switch_ftp.py "$@"; }
mkdir -p "$1"
for f in dk_debug.txt log.txt log_prev.txt; do F get switch/gow2/$f "$1/$f" >/dev/null 2>&1 && echo "got $f"; done
F rm switch/gow2/dk_debug.txt >/dev/null 2>&1 && echo "removed dk_debug.txt"
lock_release "$G2/port/switch/console.lock"
