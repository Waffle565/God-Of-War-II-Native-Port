#!/usr/bin/env bash
# gpu-dk: PC quick re-check of gow2-mile after the gpu-glow step-B cherry-pick (ffe0802; PC: PARTB on by default):
# k1 tee full mask RAWCPU=1, k2 VCHK=4 full mask (every GPU mesh batch re-linked as drawn).
cd "$(dirname "$0")/../.."
M=0x3FFF35; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"
bash port/gen/pcbuild.sh || exit 1
bash port/gen/tee.sh k1 $M GOW_GS_HW_RAWCPU=1; echo k1 done
bash port/gen/run.sh k2 430 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=4 $C; echo k2 done
grep "gs-hw-vchk4\]" port/gen/runs/k2/run.log | grep -v "key\b" | tail -3
grep -c "vchk4\] key" port/gen/runs/k2/run.log
echo ALL_DONE
