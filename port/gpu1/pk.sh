#!/bin/bash
# gow2-gpu1: pktcheck on the gpu harness (pkxgpu), CPU path and GOW_GPU_VTX=1. usage (WSL root): pk.sh [rec...] [env via ENV=]
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
B=/root/vu1h/pktcheck_${HN:-pkxgpu}
for f in ${@:-vif_f1 vif_g1 vif_g2}; do
  echo "== $f cpu"; $B "$R/$f.vifr" 2>&1 | grep -E '^runs [0-9]+:|packets differ' | cut -c1-240
  echo "== $f gpu"; env GOW_GPU_VTX=1 $ENV $B "$R/$f.vifr" 2>&1 | grep -E '^runs [0-9]+:|packets differ|gpu-vtx' | head -12 | cut -c1-240
done
