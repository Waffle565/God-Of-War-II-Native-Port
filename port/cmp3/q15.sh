#!/usr/bin/env bash
# gow2-cmp4: e7 = GPUHASH + input-kick hashes (bin12), two-pass mesh batches on the CPU
# waits for a free moment (re-checked after 1-3 s), then tee.sh (its own wait passes at once)
cd "$(dirname "$0")/../.."
busy() { powershell -NoProfile -c "if (@(Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\").Count) { exit 0 } else { exit 1 }"; }
while :; do if busy; then sleep 3; continue; fi; sleep $((1 + RANDOM % 3)); busy || break; done
bash port/cmp3/tee.sh port/cmp3/bin12 c4_e7 GOW_GPU_MESH_TEE_GPUHASH=1 GOW_GPU_MESH_TWOPASSCPU=1 > port/cmp3/e7.out 2>&1
python port/cmp3/hashdep.py port/gen/runs/c4_e7/run.log >> port/cmp3/e7.out
echo E7DONE >> port/cmp3/e7.out
