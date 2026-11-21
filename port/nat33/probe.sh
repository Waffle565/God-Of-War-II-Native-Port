#!/bin/bash
# gow2-nat33: probe harness (-DVU1PKT_PROBE33, /root/g2pk33p, pkp33) + pktcheck per recording, the [probe33] lines
set -e
D=/root/g2pk33p HN=pkp33 EXTRA=-DVU1PKT_PROBE33 bash "/mnt/c/Users/lovas/Claude/God Of War II/port/nat33/sync.sh" pktcheck
R="/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec"
for r in ${RECS:-vif_f1 vif_g1 vif_g2}; do echo "== $r"; /root/vu1h/pktcheck_pkp33 "$R/$r.vifr" 2>&1 | grep -E "probe33|^runs [0-9]+:" | cut -c1-1800; done
