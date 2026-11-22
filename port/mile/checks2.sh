#!/usr/bin/env bash
# gpu-mile2 gow2-mile: PC re-check after the restart fix + gow2-gpuk c116ad8 merge, full mask 0x3FFF35, one run at a time.
# Tees with GOW_GS_HW_RAWCPU=1 (the PC GPU's raw Z conversion is 1 ulp off: docs/gs-gpu.md), n7 = the default raw config.
cd "$(dirname "$0")/../.."
M=0x3FFF35; R="bash port/gen/run.sh"; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"; T7=15:x,22:x,30:x
$R n1 330 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 $C; echo n1 done
G0=$T7 $R n2 300 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 $C; echo n2 done
$R n3 330 GOW_GPU_MESH=$M GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1 $C; echo n3 done
G0=$T7 $R n4 300 GOW_GPU_MESH=$M GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1 $C; echo n4 done
bash port/gen/tee.sh n5 $M GOW_GS_HW_RAWCPU=1; echo n5 done
G0=$T7 bash port/gen/tee.sh n6 $M GOW_GS_HW_RAWCPU=1; echo n6 done
bash port/gen/tee.sh n7 $M; echo n7 done
for r in n1 n2 n3 n4; do echo "== $r"; python port/gen/intsum.py port/gen/runs/$r/run.log | head -40; done
echo ALL_DONE
