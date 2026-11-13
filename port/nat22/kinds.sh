#!/bin/bash
# gow2-nat22: per-kind typed us/run of two pkbench builds (median of 3 alternating runs). usage (WSL root): kinds.sh [rec] [binA] [binB]
R="/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/${1:-vif_f1}.vifr"; A=${2:-pkbench_pkx22base}; B=${3:-pkbench_pkx22}
for i in 1 2 3; do for b in $A $B; do /root/vu1h/$b "$R" 6000 5 2>&1 | awk -v b=$b '/^[0-9]+ [0-9]+ /{print b, $1, $2, $5}'; done; done |
awk '{k=$2; key=$1" "k; v[key]=v[key]" "$4; n[k]=$3} END {for (key in v) print key, v[key]}' | sort -k2n -k1 |
awk '{split($0,a," "); m=a[3]" "a[4]" "a[5]; print}'
