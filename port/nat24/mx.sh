#!/bin/bash
# gow2-nat24 probe: callers of a NAT24PROBE'd function (temporary probe in the runtime), counts per return address -> function (static binary)
B=/root/vu1h/pkbench_pkx24; R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
for f in ${F:-vif_f1}; do echo "== $f"
PKB_TYPED_ONLY=1 $B "$R/$f.vifr" 6000 1 > /root/vu1h/n24_mx.txt 2>&1
grep -a '^\[mx\]' /root/vu1h/n24_mx.txt | while read a ad c; do echo "$c $(addr2line -f -C -e $B $ad | head -1 | cut -c1-90)"; done | awk '{c=$1; $1=""; s[$0]+=c} END {for (k in s) print s[k], k}' | sort -rn | head -${N:-8}
done
