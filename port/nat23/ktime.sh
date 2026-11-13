#!/bin/bash
# gow2-nat23: per-kernel time (GOW_VU1PKT_KTIME=1) of a pkbench build on the three recordings. usage (WSL root): ktime.sh [bin] [runs]
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
for f in vif_f1 vif_g1 vif_g2; do echo "== $f"; GOW_VU1PKT_KTIME=1 /root/vu1h/${1:-pktcheck_pkx23} "$R/$f.vifr" 2>&1 | grep -E "kernels|ktime|us" | cut -c1-1500 | head -6; done
