#!/bin/bash
# gow2-nat34: x86 sync + pktcheck per recording, the [probe34] lines (a temporary probe in the worktree)
R="/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec"
D=/root/g2pk34p HN=pkp34 bash "/mnt/c/Users/lovas/Claude/God Of War II/port/nat34/sync.sh" pktcheck > /root/vu1h/n34_p.log 2>&1 || { tail -20 /root/vu1h/n34_p.log; exit 1; }
for f in vif_f1 vif_g1 vif_g2; do echo "== $f"; /root/vu1h/pktcheck_pkp34 "$R/$f.vifr" 2>&1 | grep probe34 | sed -E 's/bool vu1pkt::tv::tagT\(St&, uint8_t\*, int32_t, int32_t\) \[with K = vu1pkt::tv::([^;]*); St = ([^]]*)\]/\1 \2/' | cut -c1-120; done
