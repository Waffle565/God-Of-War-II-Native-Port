#!/bin/bash
# gow2-nat20: pktcheck runs line per stream (pkx20, or ARCH=arm pka20). usage (WSL root): pk.sh [env...]
[ $# -gt 0 ] && export "$@"
B=/root/vu1h/pktcheck_pkx20; [ "${ARCH:-x86}" = arm ] && B="qemu-aarch64 /root/vu1h/pktcheck_pka20"
for f in vif_f1 vif_g1 vif_g2; do
  $B "/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/$f.vifr" > /root/vu1h/n20_$f.log 2>&1
  echo "== $f $(grep -aE '^runs' /root/vu1h/n20_$f.log | cut -c60-220) | $(grep -a 'packets differ by kind' /root/vu1h/n20_$f.log)"
done
