#!/bin/bash
# gow2-nat19: pktcheck WITHOUT KCHECK (the shipped flow: no oracle copies, the registers left alone) on the three
# recordings; packets / carried qwords differing per recording. usage (WSL root): plain.sh [env...]   (ARCH=arm for pka)
B=/root/vu1h/pktcheck_${HN:-pkx}; [ "${ARCH:-x86}" = arm ] && B="qemu-aarch64 /root/vu1h/pktcheck_${HN:-pka}"
for f in vif_f1 vif_g1 vif_g2; do
  env "$@" $B "/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/$f.vifr" > /root/vu1h/nat19_plain.log 2>&1
  echo "== $f $(grep -E 'runs [0-9]+:' /root/vu1h/nat19_plain.log | grep -o 'packets differ [0-9]*, carried state after differs [0-9]*')"
done
