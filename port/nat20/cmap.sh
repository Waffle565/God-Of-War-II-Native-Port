#!/bin/bash
# gow2-nat20: carrymap over the three VIF streams -> /root/vu1h/cm20_<rec>.txt
cd /root/vu1h
for f in vif_f1 vif_g1 vif_g2; do ./carrymap_pkx20 "/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/$f.vifr" > cm20_$f.txt 2>&1 & done
wait
grep -H '^kind\|^runs' cm20_vif_*.txt
