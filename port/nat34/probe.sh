#!/bin/bash
# gow2-nat34: probe harness (-DVU1PKT_PROBE33, /root/g2pk34p, pkp34) + pktcheck per recording, the [probe33] lines
set -e
D=/root/g2pk34p HN=pkp34 EXTRA=-DVU1PKT_PROBE33 bash "/mnt/c/Users/lovas/Claude/God Of War II/port/nat34/sync.sh" pktcheck
R="/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec"
for r in ${RECS:-vif_f1 vif_g1 vif_g2}; do echo "== $r"; /root/vu1h/pktcheck_pkp34 "$R/$r.vifr" 2>&1 | grep -E "probe33|^runs [0-9]+:" | cut -c1-1800; done
