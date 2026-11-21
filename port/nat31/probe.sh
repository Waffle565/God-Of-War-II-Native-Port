#!/bin/bash
cd "/mnt/c/Users/lovas/Claude/God Of War II/port/nat31" && bash sync.sh pkbench > /root/vu1h/n30_pkb.log 2>&1; grep -m3 "error" /root/vu1h/n30_pkb.log
R="/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec"
for f in vif_f1 vif_g1 vif_g2; do echo "== $f"; PKB_TYPED_ONLY=1 /root/vu1h/pkbench_pkx31 "$R/$f.vifr" 6000 1 2>&1 | grep probe30 | sed "s/N6vu1pkt2tv//"; done
