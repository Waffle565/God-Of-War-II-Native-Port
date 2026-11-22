#!/usr/bin/env bash
# gpu-dk2: PC re-check of gow2-mile b792736 (bd0148b compileVariantFs substr + deko3d-only commits): copy of checks6.sh
# k3 tee full mask RAWCPU=1, k4 VCHK=4 full mask (every GPU mesh batch re-linked as drawn).
cd "$(dirname "$0")/../.."
M=0x3FFF35; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"
bash port/gen/pcbuild.sh || exit 1
bash port/gen/tee.sh k3 $M GOW_GS_HW_RAWCPU=1; echo k3 done
bash port/gen/run.sh k4 430 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=4 $C; echo k4 done
grep "gs-hw-vchk4\]" port/gen/runs/k4/run.log | grep -v "key\b" | tail -3
grep -c "vchk4\] key" port/gen/runs/k4/run.log
echo ALL_DONE
