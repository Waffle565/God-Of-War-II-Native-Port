#!/bin/bash
# gow2-nat28: interleaved pinned pkbench A/B of typed totals. usage (WSL root): ab.sh [rounds] [binA] [binB]
export PKB_TYPED_ONLY=1
for i in $(seq ${1:-2}); do for b in ${2:-pkbench_pkx28base} ${3:-pkbench_pkx28}; do
  echo "$b $(bash '/mnt/c/Users/lovas/Claude/God Of War II/port/nat28/bench.sh' $b ${REPS:-3} | grep -oE 'typed [0-9.]+' | awk '{printf "%s ", $2}')"
done; done
