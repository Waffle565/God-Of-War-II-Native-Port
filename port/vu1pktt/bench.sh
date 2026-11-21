#!/bin/bash
# gow2-pktt: pkbench over the VIF streams. usage: bench.sh [binary suffix] [recordings...]
B=/root/vu1h/pkbench_${HN:-pkx}
[ "${ARCH:-x86}" = arm ] && B="qemu-aarch64 /root/vu1h/pkbench_${HN:-pka}"
cd '/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
for r in ${@:-vif_f1 vif_g1 vif_g2}; do echo "== $r"; $B $r.vifr ${RUNS:-6000} ${REPS:-5}; done
