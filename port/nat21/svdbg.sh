#!/bin/bash
# gow2-nat21: sync + pktcheck KCHECK with SVDBG=1 (the first sview misses printed). usage (WSL root): svdbg.sh
bash '/mnt/c/Users/lovas/Claude/God Of War II/port/nat21/sync.sh' pktcheck > /root/vu1h/n21_q.log 2>&1 || { tail -20 /root/vu1h/n21_q.log; exit 1; }
for f in vif_f1 vif_g1; do
  SVDBG=1 GOW_VU1PKT_KCHECK=1 /root/vu1h/pktcheck_pkx21 "/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/$f.vifr" > /root/vu1h/n21_sv.log 2>&1
  echo "== $f"; grep -a '^\[sview\]' /root/vu1h/n21_sv.log | head -6; grep -ao 'kcheck-bad.*' /root/vu1h/n21_sv.log | cut -c1-120
done
