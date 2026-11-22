#!/usr/bin/env bash
# gpu-mile2: after the family 16 UV fix + gow2-part2 merge. Tees with RAWCPU=1 (PC GPU raw Z 1 ulp), h4 = default raw.
cd "$(dirname "$0")/../.."
M=0x3FFF35; R="bash port/gen/run.sh"; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"; T7=15:x,22:x,30:x
bash port/gen/tee.sh h1 0x10000 GOW_GS_HW_RAWCPU=1; echo h1 done
bash port/gen/tee.sh h2 $M GOW_GS_HW_RAWCPU=1; echo h2 done
G0=$T7 bash port/gen/tee.sh h3 $M GOW_GS_HW_RAWCPU=1; echo h3 done
$R h5 330 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 $C; echo h5 done
$R h6 330 GOW_GPU_MESH=$M GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1 $C; echo h6 done
bash port/gen/tee.sh h4 $M; echo h4 done
for r in h5 h6; do echo "== $r"; python port/gen/intsum.py port/gen/runs/$r/run.log | head -40; done
echo ALL_DONE
