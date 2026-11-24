#!/usr/bin/env bash
# gow2-cmp4: e5 = GPUHASH with texture + palette hashes (bin11), mesh on
# waits for a free moment (re-checked after 1-3 s), then tee.sh (its own wait passes at once)
cd "$(dirname "$0")/../.."
busy() { powershell -NoProfile -c "if (@(Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\").Count) { exit 0 } else { exit 1 }"; }
while :; do if busy; then sleep 3; continue; fi; sleep $((1 + RANDOM % 3)); busy || break; done
bash port/cmp3/tee.sh port/cmp3/bin11 c4_e5 GOW_GPU_MESH_TEE_GPUHASH=1 > port/cmp3/e5.out 2>&1
python port/cmp3/hashdep.py port/gen/runs/c4_e5/run.log >> port/cmp3/e5.out
echo E5DONE >> port/cmp3/e5.out
