#!/bin/bash
# gow2-nat17: KCHECK kernel counts + bad per recording (x86 pkx, or ARCH=arm). usage (WSL root): kc.sh [env...]
B=/root/vu1h/pktcheck_${HN:-pkx}; [ "${ARCH:-x86}" = arm ] && B="qemu-aarch64 /root/vu1h/pktcheck_${HN:-pka}"
for f in vif_f1 vif_g1 vif_g2; do
  echo "== $f"; env GOW_VU1PKT_KCHECK=1 "$@" $B "/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/$f.vifr" > /root/vu1h/nat17_kc.log 2>&1
  grep -m3 'differs' /root/vu1h/nat17_kc.log | cut -c1-200
  grep -E 'runs [0-9]+:' /root/vu1h/nat17_kc.log | grep -o 'packets differ [0-9]*, carried state after differs [0-9]*'
  grep 'kernels' /root/vu1h/nat17_kc.log | sed -E 's/.*kernels/kernels/' | cut -c1-600
done
