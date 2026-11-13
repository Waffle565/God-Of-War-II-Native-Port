#!/bin/bash
# gow2-nat22: x86 pkbench A/B of two harness builds (default: the baseline copy pkbench_pkx22base vs pkbench_pkx22), N rounds,
# "typed" ms of the typed-able runs per recording. usage (WSL root): ab.sh [rounds] [binA] [binB] [env...]
N=${1:-3}; A=${2:-pkbench_pkx22base}; B=${3:-pkbench_pkx22}; [ $# -ge 3 ] && shift 3 || shift $#; [ $# -gt 0 ] && export "$@"
F=${F:-vif_f1 vif_g1 vif_g2}
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
for i in $(seq $N); do
  for b in $A $B; do
    l="$b:"; for f in $F; do l="$l $f $(/root/vu1h/$b "$R/$f.vifr" 6000 5 2>&1 | grep -E '^total' | grep -oE 'typed [0-9.]+' | cut -d' ' -f2)"; done; echo "$l"
  done
done
