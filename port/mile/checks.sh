#!/usr/bin/env bash
# gpu-res gow2-mile: PC re-check of the merged tree (exe port/gen/bin = gow2-mile), one run at a time, full mask 0x77F35
cd "$(dirname "$0")/../.."
R="bash port/gen/run.sh"; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"
$R m1 330 GOW_GPU_MESH=0x77F35 GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 $C; echo m1 done
G0=15:x,22:x,30:x $R m2 300 GOW_GPU_MESH=0x77F35 GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 $C; echo m2 done
G0=15:x,22:x,30:x bash port/gen/tee.sh m3 0x77F35; echo m3 done
bash port/gen/tee.sh m4 0x77F35; echo m4 done
echo ALL_DONE
