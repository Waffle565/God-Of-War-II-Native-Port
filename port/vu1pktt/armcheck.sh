#!/bin/bash
# gow2-pktt: aarch64 tools build (pka) + pktcheck on the streams + reccheck on the records through qemu
free -g | sed -n 2p
cd '/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'
ARCH=arm HN=pka bash sync.sh pktcheck reccheck pkbench 2>&1 | tail -4 || exit 1
cd '/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
for r in vif_f1 vif_g1 vif_g2; do echo "== $r"; qemu-aarch64 /root/vu1h/pktcheck_pka $r.vifr 2>&1 | grep -E "^runs|^micro"; done
cd '/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'
[ "$1" = rec ] && ARCH=arm GOW_VU1PKT_FAMILY=1 bash reccheck.sh all 2>&1 | grep -E '^kind' | grep -v 'packets differ 0, carried differ 0'
echo ARMCHECK_DONE
