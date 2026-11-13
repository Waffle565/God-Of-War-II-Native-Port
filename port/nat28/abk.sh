#!/bin/bash
# gow2-nat24: interleaved pkbench A/B (pinned to one core: the host's cores differ in speed), per-kind lines for KINDS and the typed total.
# usage (WSL root): abk.sh [rounds] [binA] [binB]   env F (recordings), KINDS (regex, default "6|12"), CPU
K=$(echo "${KINDS:-6,12}" | tr , "|"); N=${1:-2}; A=${2:-pkbench_pkx28base}; B=${3:-pkbench_pkx28}
for i in $(seq $N); do for b in $A $B; do
  echo "$b $(F="${F:-vif_f1 vif_g1 vif_g2}" bash '/mnt/c/Users/lovas/Claude/God Of War II/port/nat24/kinds.sh' $b | grep -E "^($K) |total" | grep -oE "^($K) [0-9]+ [0-9.]+ [0-9]+ [0-9.]+|typed [0-9.]+ ms" | awk '{ if ($1=="typed") printf "| %s ", $2; else printf "k%s %s ", $1, $5 }')"
done; done
