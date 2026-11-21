#!/bin/bash
R="/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec"
for f in vif_f1 vif_g1 vif_g2; do echo "== $f"; /root/vu1h/pktcheck_pkp34 "$R/$f.vifr" 2>&1 | grep probe34 | grep -oE "K = [^;]*|bound [0-9]+ rest [0-9]+" | paste - -; done
