#!/usr/bin/env bash
# gpu-int: the integration checks after the gow2-gpuk merge, one run at a time
cd "$(dirname "$0")/../.."
R="bash port/gen/run.sh"; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"
$R i1 330 GOW_GPU_MESH=0x73F35 GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_SETCHK=1 $C; echo i1 done
G0=15:x,22:x,30:x $R i2 300 GOW_GPU_MESH=0x73F35 GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_SETCHK=1 $C; echo i2 done
$R i3 330 GOW_GPU_MESH=0x73F35 GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1 $C; echo i3 done
G0=15:x,22:x,30:x $R i4 300 GOW_GPU_MESH=0x73F35 GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1 $C; echo i4 done
$R i5 330 GOW_GPU_MESH=0 GOW_VU1PKT_FAMCHK=6; echo i5 done
bash port/gen/tee.sh i6 0x73F35; echo i6 done
G0=15:x,22:x,30:x bash port/gen/tee.sh i7 0x73F35; echo i7 done
echo ALL_DONE
