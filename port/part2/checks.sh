#!/usr/bin/env bash
# gpu-part2: the axes (form 3) checks, one PC run at a time. usage: checks.sh [names...] (default: all)
cd "$(dirname "$0")/../.."
R="bash port/part2/run.sh"; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"; M=0x73F35
ALL="$*"
run() { n=$1; shift; if [ -z "$ALL" ] || echo " $ALL " | grep -q " $n "; then "$@"; echo "$n done"; fi; }
run a1 $R a1 330 GOW_GPU_MESH=$M GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_SETCHK=1 GOW_GPU_MESH_VSTATE=1 $C
run a2 env G0=15:x,22:x,30:x $R a2 330 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 $C
run k0 $R k0 240 GOW_GPU_MESH=$M GOW_VU1PKT_KINDTIME=1 GOW_VU1PKT_PARTCENSUS=1 GOW_GPU_MESH_PARTQ=0 $C
run k1 $R k1 240 GOW_GPU_MESH=$M GOW_VU1PKT_KINDTIME=1 GOW_VU1PKT_PARTCENSUS=1 $C
run t1 bash port/part2/tee.sh t1 0x10000
echo ALL_DONE
