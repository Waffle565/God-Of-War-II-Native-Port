#!/bin/bash
# gow2-nat22: per-kind typed us/run of pkbench_pkx22 with env A (none) / B (args), 3 alternating runs. usage: kinds2.sh rec VAR=v ...
R="/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/$1.vifr"; shift
for i in 1 2 3; do for m in A B; do
  if [ $m = A ]; then o=$(/root/vu1h/pkbench_pkx22 "$R" 6000 5 2>&1); else o=$(env "$@" /root/vu1h/pkbench_pkx22 "$R" 6000 5 2>&1); fi
  echo "$o" | awk -v b=$m '/^[0-9]+ [0-9]+ /{print b, $1, $5}'; done; done |
awk '{key=$1" "$2; v[key]=v[key]" "$3} END {for (key in v) print key, v[key]}' | sort -k2n -k1
