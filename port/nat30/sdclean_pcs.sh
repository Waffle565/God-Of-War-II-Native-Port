#!/bin/bash
# gow2-nat30: delete only switch/gow2/log.txt and log_prev.txt from the SD (leftovers of earlier sessions), under the
# console lock; prints the switch/gow2 listing after. Output redacted by the caller's sed (console address / FTP user).
G2="/c/Users/lovas/Claude/God Of War II"
LOCK="$G2/port/switch/console.lock"
cd "/c/Users/lovas/Claude/God Of War" || exit 1
while [ -f "$LOCK" ]; do sleep 30; done
echo "gow2-nat30 $(date '+%Y-%m-%d %H:%M') (SD cleanup: sampler pcs files)" > "$LOCK"
trap 'rm -f "$LOCK"' EXIT INT TERM
export TRANSFER=ftp
source tools/switch_lib.sh
sw_transfer >/dev/null
for f in pcs_GSWorker.txt pcs_GameThread.txt pcs_GSStage.txt pcs_GSThread.txt; do F rm "switch/gow2/$f" >/dev/null 2>&1 && echo "deleted $f" || echo "not deleted / absent: $f"; done
F ls switch/gow2 2>&1
