#!/usr/bin/env bash
# gow2-cmp4: e4 = both renderers on the same path (GOW_GPU_MESH=0 tee, GPUHASH): pure nondeterminism?
# waits for a free moment (re-checked after 1-3 s), then tee.sh (its own wait passes at once)
cd "$(dirname "$0")/../.."
busy() { powershell -NoProfile -c "if (@(Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\").Count) { exit 0 } else { exit 1 }"; }
while :; do if busy; then sleep 3; continue; fi; sleep $((1 + RANDOM % 3)); busy || break; done
MESH=0 bash port/cmp3/tee.sh port/cmp3/bin8 c4_e4 GOW_GPU_MESH_TEE_GPUHASH=1 > port/cmp3/e4.out 2>&1
python port/cmp3/hashdep.py port/gen/runs/c4_e4/run.log >> port/cmp3/e4.out
echo E4DONE >> port/cmp3/e4.out
