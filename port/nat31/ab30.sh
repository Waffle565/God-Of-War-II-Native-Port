#!/bin/bash
# gow2-nat31: x86 pkbench (pinned) typed ms per 6000 runs, env A vs env B interleaved on one binary. usage (WSL root): ab30.sh <rounds> "<envA>" "<envB>"
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
N=$1; A=$2; B=$3
for i in $(seq $N); do for e in "$A" "$B"; do
  t=""; for f in ${F:-vif_f1 vif_g1 vif_g2}; do
    v=$(env $e PKB_TYPED_ONLY=1 taskset -c ${CPU:-2} /root/vu1h/${BIN:-pkbench_pkx31} "$R/$f.vifr" 6000 ${REPS:-5} 2>&1 | grep -oE "typed [0-9.]+ ms" | head -1 | grep -oE "[0-9.]+")
    t="$t $f=$v"; done
  echo "[${e:-on}]$t"
done; done
