#!/bin/bash
# gow2-nat23: user-space instruction counts (perf stat, load-independent) of two pkbench builds per recording, 1 rep.
# usage (WSL root): icount.sh [binA] [binB]
P=/usr/lib/linux-tools/6.18.54.1-microsoft-standard-WSL2/bin/perf
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
for f in vif_f1 vif_g1 vif_g2; do for b in ${1:-pkbench_pkx23base} ${2:-pkbench_pkx23}; do
  echo "$f $b $($P stat -x, -e instructions:u /root/vu1h/$b "$R/$f.vifr" 6000 1 2>&1 >/dev/null | grep instructions | cut -d, -f1)"
done; done
