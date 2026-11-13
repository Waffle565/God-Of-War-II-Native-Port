#!/bin/bash
# gow2-nat23: perf hot functions of a pkbench build per recording (user space; addresses resolved with addr2line).
# usage (WSL root): hot.sh [bin] [N]
P=/usr/lib/linux-tools/6.18.54.1-microsoft-standard-WSL2/bin/perf
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'; B=/root/vu1h/${1:-pkbench_pkx23base}
for f in vif_f1 vif_g1 vif_g2; do echo "== $f"
  $P record -q -e cycles:u -o /root/vu1h/n23_perf.data $B "$R/$f.vifr" 6000 2 >/dev/null 2>&1
  $P report -q -i /root/vu1h/n23_perf.data --no-children --sort sym 2>/dev/null | awk '{print $1, $NF}' | head -400 > /root/vu1h/n23_hot.txt
  # fold sample addresses into functions
  awk '{print $2}' /root/vu1h/n23_hot.txt | addr2line -f -C -e $B | awk 'NR%2==1' | sed -E 's/\(.*//' > /root/vu1h/n23_fn.txt
  paste -d' ' <(awk '{print $1}' /root/vu1h/n23_hot.txt) /root/vu1h/n23_fn.txt | awk '{p=$1; sub(/%/,"",p); $1=""; s[$0]+=p} END {for (k in s) printf "%5.1f%% %s\n", s[k], k}' | sort -rn | head -${2:-15} | cut -c1-150
done; rm -f /root/vu1h/n23_perf.data /root/vu1h/n23_hot.txt /root/vu1h/n23_fn.txt
