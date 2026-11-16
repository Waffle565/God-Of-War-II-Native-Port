#!/bin/bash
# gow2-gpu11: fetch the newest Atmosphère crash report(s) of the game (sdmc:/atmosphere/crash_reports) into <out dir>.
# Takes port/switch/console.lock for the FTP session (sys-ftpd serves one connection), output redacted.
# usage: crashrep.sh <out dir> [count, default 2]
set -u
G2="/c/Users/lovas/Claude/God Of War II"
OUT=$1; N=${2:-2}
LOCK="$G2/port/switch/console.lock"
cd "/c/Users/lovas/Claude/God Of War" || exit 1
RED="$G2/port/hw/redact_run.py"
[ -f "$LOCK" ] && { echo "console locked: $(cat "$LOCK")"; exit 1; }
echo "gow2-gpu11 $(date '+%Y-%m-%d %H:%M') (crash report fetch)" > "$LOCK"
trap 'rm -f "$LOCK"' EXIT INT TERM
mkdir -p "$OUT"
F() { timeout 120 python -I "$RED" python -I tools/switch_ftp.py "$@"; }
F ls atmosphere/crash_reports > "$OUT/crash_ls.txt" 2>&1
for f in $(grep -o "[0-9]*_0100d0d0600c0000.log" "$OUT/crash_ls.txt" | sort | tail -n "$N"); do
  F get "atmosphere/crash_reports/$f" "$OUT/$f" >/dev/null 2>&1 && echo "got $f"
done
