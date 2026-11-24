#!/usr/bin/env bash
# gow2-cmp2 queue: after tee17.sh, a tee trace window with per-draw pixel compare on the sh19 runner (bin_sh16 = f93ac7d)
cd "$(dirname "$0")/../.."
until grep -q ALL_DONE port/cmp2/tee17.out; do sleep 20; done
while powershell -NoProfile -c "if (@(Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\").Count) { exit 0 } else { exit 1 }"; do sleep 20; done
SECS=600 SHOTS=$(seq -s, 7800 10 8400) BIN="$PWD/port/pcsx2cmp/bin_sh16" bash port/gen/tee.sh tee_c19_tr 0x3FFF35 GOW_EE_PACE_STEPS=64 \
  GOW_GPU_MESH_TEE_TRACE=7800 GOW_GPU_MESH_TEE_TRACE_TO=8400 GOW_GPU_MESH_TEE_PIXCMP=1
grep -c "tee-pix\]" port/gen/runs/tee_c19_tr/run.log; echo Q1_DONE
