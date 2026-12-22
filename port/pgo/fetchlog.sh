#!/bin/bash
# gow2-pgo: under the console lock, pull sdmc:/switch/gow2/log.txt and the newest Atmosphère crash report(s) to <out dir>
# (no game run; nothing written to the SD). usage: fetchlog.sh <out dir>
G2="/c/Users/lovas/Claude/God Of War II"; OUT="$1"; mkdir -p "$OUT"
cd "/c/Users/lovas/Claude/God Of War" || exit 1
RED="$G2/port/hw/redact_run.py"
source "$G2/port/hw/console_lock.sh"
lock_take "$G2/port/switch/console.lock" "gow2-pgo $(date '+%Y-%m-%d %H:%M') (log fetch)" || exit 1
trap 'lock_release "$G2/port/switch/console.lock"' EXIT
F() { timeout 300 python -I "$RED" python -I tools/switch_ftp.py "$@"; }
F get switch/gow2/log.txt "$OUT/log.txt" >/dev/null && echo "log pulled"
F ls atmosphere/crash_reports > "$OUT/crash_ls.txt" 2>&1
tail -3 "$OUT/crash_ls.txt"
last=$(grep -oE "[0-9]+_[0-9a-f]+\.log" "$OUT/crash_ls.txt" | sort | tail -1)
[ -n "$last" ] && F get "atmosphere/crash_reports/$last" "$OUT/$last" >/dev/null && echo "crash report $last pulled"
