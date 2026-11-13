#!/bin/bash
# gow2-nat22: pkbench_pkx22 with env A (default: every typed form) / B (args) alternating, N rounds, typed ms per recording.
# usage (WSL root): tvab.sh N VAR=value ...   e.g. tvab.sh 4 GOW_VU1PKT_TV2=0xFFFFFFFFFFFFFFFD
N=$1; shift
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
for i in $(seq $N); do
  for m in A B; do
    l="$m:"; for f in ${F:-vif_f1 vif_g1 vif_g2}; do
      if [ $m = A ]; then v=$(/root/vu1h/pkbench_pkx22 "$R/$f.vifr" 6000 5 2>&1); else v=$(env "$@" /root/vu1h/pkbench_pkx22 "$R/$f.vifr" 6000 5 2>&1); fi
      l="$l $f $(echo "$v" | grep -E '^total' | grep -oE 'typed [0-9.]+' | cut -d' ' -f2)"; done; echo "$l"
  done
done
