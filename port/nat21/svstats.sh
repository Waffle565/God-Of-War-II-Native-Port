#!/bin/bash
# gow2-nat21: the stream views / batch stream table (GOW_VU1PKT_SVSTATS=1) per recording on pkx21 (ARCH=arm: pka21). usage (WSL root): svstats.sh [env...]
[ $# -gt 0 ] && export "$@"
B=/root/vu1h/pktcheck_pkx21; [ "${ARCH:-x86}" = arm ] && B="qemu-aarch64 /root/vu1h/pktcheck_pka21"
for f in vif_f1 vif_g1 vif_g2; do
  GOW_VU1PKT_SVSTATS=1 $B "/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/$f.vifr" > /root/vu1h/n21_sv.log 2>&1
  echo "== $f $(grep -a '^runs' /root/vu1h/n21_sv.log | cut -c100-220)"
  grep -ao "sv views.*" /root/vu1h/n21_sv.log | sed -E "s/ kernels.*//" | cut -c1-1400
done
