#!/usr/bin/env bash
# gpu-mile3: milestone config = mask 0x3FFF35 with particle step B off (GOW_GPU_MESH_PARTB=0, the Switch default), both input
# sets, full length (430 s). Tees with RAWCPU=1 (PC GPU raw Z 1 ulp). i1/i2 tee, i3/i4 VCHK+SETCHK, i5/i6 CHECK+KEYCHK+VSTATE.
cd "$(dirname "$0")/../.."
M=0x3FFF35; B=GOW_GPU_MESH_PARTB=0; R="bash port/gen/run.sh"; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"; T7=15:x,22:x,30:x
bash port/gen/tee.sh i1 $M GOW_GS_HW_RAWCPU=1 $B; echo i1 done
G0=$T7 bash port/gen/tee.sh i2 $M GOW_GS_HW_RAWCPU=1 $B; echo i2 done
$R i3 430 GOW_GPU_MESH=$M $B GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 $C; echo i3 done
G0=$T7 $R i4 430 GOW_GPU_MESH=$M $B GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 $C; echo i4 done
$R i5 430 GOW_GPU_MESH=$M $B GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1 $C; echo i5 done
G0=$T7 $R i6 430 GOW_GPU_MESH=$M $B GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1 $C; echo i6 done
for r in i3 i4 i5 i6; do echo "== $r"; python port/gen/intsum.py port/gen/runs/$r/run.log | head -40; done
echo ALL_DONE
