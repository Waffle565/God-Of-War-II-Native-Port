#!/usr/bin/env bash
# gow2-cmp4: e8 = e7 on bin13 (full ring keeps two-pass batches whole)
# waits for a free moment (re-checked after 1-3 s), then tee.sh (its own wait passes at once)
cd "$(dirname "$0")/../.."
busy() { powershell -NoProfile -c "if (@(Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\").Count) { exit 0 } else { exit 1 }"; }
while :; do if busy; then sleep 3; continue; fi; sleep $((1 + RANDOM % 3)); busy || break; done
bash port/cmp3/tee.sh port/cmp3/bin13 c4_e8 GOW_GPU_MESH_TEE_GPUHASH=1 GOW_GPU_MESH_TWOPASSCPU=1 > port/cmp3/e8.out 2>&1
python port/cmp3/hashdep.py port/gen/runs/c4_e8/run.log >> port/cmp3/e8.out
grep -c "ring-idle" port/gen/runs/c4_e8/run.log >> port/cmp3/e8.out; grep "ring-idle" port/gen/runs/c4_e8/run.log | tail -2 >> port/cmp3/e8.out
echo E8DONE >> port/cmp3/e8.out
