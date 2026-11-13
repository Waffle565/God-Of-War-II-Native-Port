#!/bin/bash
# gow2-nat26: pkbench typed totals + set-up memo stats per recording. usage (WSL root): bench.sh [bin] [reps] [cpu]
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
for f in ${F:-vif_f1 vif_g1 vif_g2}; do
  echo "== $f $(taskset -c ${3:-2} /root/vu1h/${1:-pkbench_pkx26} "$R/$f.vifr" 6000 ${2:-3} 2>&1 | grep -oE "grpmemo.{0,110}|typed [0-9.]+ ms" | tr '\n' ' ')"
done
