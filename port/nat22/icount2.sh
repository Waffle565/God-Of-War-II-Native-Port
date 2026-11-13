#!/bin/bash
# gow2-nat22: user instruction counts of pkbench_pkx22 per recording with env settings (one per arg; "-" = none).
P=/usr/lib/linux-tools/6.18.54.1-microsoft-standard-WSL2/bin/perf
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
for f in vif_f1 vif_g1 vif_g2; do l="$f"; for e in "$@"; do
  [ "$e" = - ] && e=X=1
  l="$l | $e $(env $e $P stat -x, -e instructions:u /root/vu1h/${B:-pkbench_pkx22} "$R/$f.vifr" 6000 1 2>&1 >/dev/null | grep instructions | cut -d, -f1)"
done; echo "$l"; done
