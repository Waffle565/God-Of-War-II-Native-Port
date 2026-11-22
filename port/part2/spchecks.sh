#!/usr/bin/env bash
# gpu-sprite (gow2-part2): the family 16 sprite / line checks (forms 4 / 5), one PC run at a time. usage: spchecks.sh [names...]
# s1 VCHK=3 (default inputs; s1b family 16 alone + GOW_GPU_MESH_PRIMTEST), s2 CHECK / KEYCHK / SETCHK / VSTATE (default inputs), t1 / t2 tee family 16 alone (t2: GOW_GPU_MESH_PARTP=0)
cd "$(dirname "$0")/../.."
R="bash port/part2/run.sh"; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"; M=0x73F35
ALL="$*"
run() { n=$1; shift; if [ -z "$ALL" ] || echo " $ALL " | grep -q " $n "; then "$@"; echo "$n done"; fi; }
run s1 $R s1 330 GOW_GPU_MESH=$M GOW_GPU_MESH_PRIMTEST=400 GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 $C
run s1b $R s1b 400 GOW_GPU_MESH=0x10000 GOW_GPU_MESH_PRIMTEST=400 GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 $C
run s2 $R s2 330 GOW_GPU_MESH=$M GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_SETCHK=1 GOW_GPU_MESH_VSTATE=1 $C
run t1 bash port/part2/tee.sh t1s 0x10000
run t2 bash port/part2/tee.sh t2s 0x10000 GOW_GPU_MESH_PARTP=0
echo ALL_DONE
