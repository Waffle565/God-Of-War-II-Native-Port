#!/bin/bash
# gow2-nat34: pktcheck (plain, then KCHECK) of the current pkx34 harness on the three recordings (no sync). usage (WSL root): pk.sh
R="/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec"
for f in vif_f1 vif_g1 vif_g2; do
  echo "== $f"
  /root/vu1h/pktcheck_pkx34 "$R/$f.vifr" 2>&1 | grep -E "^runs [0-9]+:" | cut -c1-170
  GOW_VU1PKT_KCHECK=1 /root/vu1h/pktcheck_pkx34 "$R/$f.vifr" 2>&1 | grep -E "vu1pkt-k\]" | cut -c1-90 | sort | uniq -c | head -4
done
