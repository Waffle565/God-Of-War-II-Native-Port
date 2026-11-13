#!/bin/bash
# gow2-nat24: run pkbench (typed only, 1 rep) on recordings, grep its stderr for a probe tag. usage: run1.sh <grep> [bin]
for f in ${F:-vif_f1 vif_g1 vif_g2}; do echo "== $f"; PKB_TYPED_ONLY=1 /root/vu1h/${2:-pkbench_pkx24} "/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/$f.vifr" 6000 1 2>&1 | grep -a "$1" | cut -c1-300; done
