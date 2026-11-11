#!/bin/bash
# gow2-pkt2: pktcheck over every VIF stream recording (x86 harness pkx, or ARCH=arm: pka through qemu-aarch64)
# usage (WSL root): checkall.sh [recording ...]   (default: vif_f1 vif_g1 vif_g2)
REC='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
B=/root/vu1h/pktcheck_${HN:-pkx}
[ "${ARCH:-x86}" = arm ] && B="qemu-aarch64 /root/vu1h/pktcheck_${HN:-pka}"
for f in ${@:-vif_f1 vif_g1 vif_g2}; do
  echo "== $f"
  $B "$REC/$f.vifr" 2>&1 | tail -${TAILN:-5}
done
