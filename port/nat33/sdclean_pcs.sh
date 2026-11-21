#!/bin/bash
# gow2-nat33 (from port/nat30/sdclean_pcs.sh): delete stray sampler files (pcs_*.txt) from switch/gow2 on the SD under the
# console lock; prints the switch/gow2 listing after. All output through port/hw/redact_run.py.
G2="/c/Users/lovas/Claude/God Of War II"
LOCK="$G2/port/switch/console.lock"
cd "/c/Users/lovas/Claude/God Of War" || exit 1
exec > >(python -I "$G2/port/hw/redact_run.py") 2>&1
while [ -f "$LOCK" ]; do sleep 30; done
echo "gow2-nat33 $(date '+%Y-%m-%d %H:%M') (SD cleanup: sampler pcs files)" > "$LOCK"
trap 'rm -f "$LOCK"' EXIT INT TERM
export TRANSFER=ftp
source tools/switch_lib.sh
sw_transfer >/dev/null
for f in pcs_GSWorker.txt pcs_GameThread.txt pcs_GSStage.txt pcs_GSThread.txt; do F rm "switch/gow2/$f" >/dev/null 2>&1 && echo "deleted $f" || echo "not deleted / absent: $f"; done
F ls switch/gow2 2>&1
