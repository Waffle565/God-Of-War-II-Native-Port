#!/usr/bin/env bash
# gpu-dk2: after checks7 (k3 tee had 13 / 121 nonzero incl. a title-screen shot 46 %): k5 VCHK=3 full mask (GPU vertex
# stage vs the CPU model, real compile) on gow2-mile 2040b40 (mesh main without return), k6 a second tee for run variance
cd "$(dirname "$0")/../.."
M=0x3FFF35; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"
bash port/gen/run.sh k5 330 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 $C; echo k5 done
grep "gs-hw-vchk\]" port/gen/runs/k5/run.log | tail -2
bash port/gen/tee.sh k6 $M GOW_GS_HW_RAWCPU=1; echo k6 done
echo ALL_DONE
