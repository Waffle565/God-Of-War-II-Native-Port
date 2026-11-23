#!/usr/bin/env bash
# gpu-sh6: PC checks of ext gow2-sh (empty mesh batches not expanded): e1 GOW_GPU_MESH_EMPTY=2 (bad must be 0) + CHECK /
# KEYCHK / VSTATE, e2 tee RAWCPU=1 (default EMPTY=1). Max 1 PC instance (waits).
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/sh/${PCBIN:-bin6}"
waitfree() { while powershell -NoProfile -c "if (Get-Process ps2EntryRunner -ErrorAction SilentlyContinue) { exit 0 } else { exit 1 }"; do sleep 20; done; }
M=0x3FFF35; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"
S=${ONLY:-12}
case $S in *1*) waitfree
bash port/gen/run.sh sh6e1 330 GOW_GPU_MESH=$M GOW_GPU_MESH_EMPTY=2 GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1 $C; echo e1 done
grep -E "empty batches|keychk\]|gpu-mesh-check\]" port/gen/runs/sh6e1/run.log | tail -6 | cut -c1-250; grep -E "vstate\]" port/gen/runs/sh6e1/run.log | tail -2 | cut -c1-250;; esac
case $S in *2*) waitfree; bash port/gen/tee.sh tee_sh6e2 $M GOW_GS_HW_RAWCPU=1; echo e2 done;; esac
echo ALL_DONE
