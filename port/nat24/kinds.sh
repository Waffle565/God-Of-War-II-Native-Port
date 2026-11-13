#!/bin/bash
# gow2-nat24: pkbench per-kind table (typed us / run) of a build on the recordings. usage (WSL root): kinds.sh [bin] [reps]
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
for f in ${F:-vif_f1 vif_g1 vif_g2}; do echo "== $f"; taskset -c ${CPU:-2} /root/vu1h/${1:-pkbench_pkx24base} "$R/$f.vifr" 6000 ${2:-5} 2>&1 | grep -vE '^\[' | awk 'NR==1||$4>0||/parse|total/' ; done
