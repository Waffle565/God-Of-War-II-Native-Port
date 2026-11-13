#!/bin/bash
# gow2-gpu2: gpubench (tools/vu1/pkt/gpubench.cpp) VTX=0 vs 1 on recordings. usage: gb.sh "<recs>" [reps]
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
for r in $1; do for v in 0 1; do
  echo "== $r VTX=$v"; env GOW_GPU_VTX=$v /root/vu1h/gpubench_${HN:-pkxgpu} "$R/$r.vifr" ${2:-3} 2>/dev/null | tail -${T:-1}
done; done
