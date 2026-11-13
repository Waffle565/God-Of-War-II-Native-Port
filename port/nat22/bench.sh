#!/bin/bash
# gow2-nat22: x86 speed A B A B on pkbench_pkx22 (build: tools/vu1/pkt/build.sh x86 pkx22 pkbench): A = every TV bit on
# (the shipped path), B = GOW_VU1PKT_TV=$TB (default: nat22's new bits 34-36 clear: the register flow before nat22).
# usage (WSL root): bench.sh [recording] [TB]
R="/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/${1:-vif_f1}.vifr"; TB=${2:-0xFFFFFFE3FFFFFFFF}
for m in A B A B; do
  [ $m = A ] && T=0xFFFFFFFFFFFFFFFF || T=$TB
  echo "== $m $(GOW_VU1PKT_TV=$T /root/vu1h/pkbench_pkx22 "$R" 6000 5 2>&1 | grep -E '^total' | awk '{printf "%s | ", $0}' | cut -c1-400)"
done
