#!/usr/bin/env bash
# gpu-glow: checks of the GL link fix (mesh fragment variants keep every varying, GOW_GPU_MESH_FSKEEP default on) with
# particle step B on (GOW_GPU_MESH_PARTB=1). Tees with RAWCPU=1 (PC GPU raw Z 1 ulp). Logs port/glow/runs/<name>.
cd "$(dirname "$0")/../.."
M=0x3FFF35; B="GOW_GPU_MESH_PARTB=1"; R="bash port/glow/run.sh"; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"; T7=15:x,22:x,30:x
$R r3 430 GOW_GPU_MESH=$M $B $C GOW_GPU_MESH_VCHK=4 GOW_GPU_MESH_VCHK_AT=150 GOW_GS_HW_RAWCPU=1; echo r3 done
bash port/glow/tee.sh t1 0x10000 $B GOW_GS_HW_RAWCPU=1; echo t1 done
bash port/glow/tee.sh t2 $M $B GOW_GS_HW_RAWCPU=1; echo t2 done
G0=$T7 bash port/glow/tee.sh t3 $M $B GOW_GS_HW_RAWCPU=1; echo t3 done
$R c1 330 GOW_GPU_MESH=$M $B $C GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1; echo c1 done
$R c2 330 GOW_GPU_MESH=$M $B $C GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1; echo c2 done
for r in c1 c2; do echo "== $r"; python port/gen/intsum.py port/glow/runs/$r/run.log | head -40; done
echo ALL_DONE
