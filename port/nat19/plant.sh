#!/bin/bash
# gow2-nat19: planted-error run: sync (pktcheck + kself), KCHECK counts / first messages of id $1, plain pktcheck, kself
H='/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'; P='/mnt/c/Users/lovas/Claude/God Of War II/port'
ID=${1:-rpro}
bash "$H/sync.sh" pktcheck kself > /root/vu1h/nat19_s.log 2>&1 || { tail -20 /root/vu1h/nat19_s.log; exit 1; }
bash "$P/nat17/kc.sh" 2>&1 | grep -oE "== .*|$ID [0-9/ ]+|kcheck-bad[ 0-9]*" | tr '\n' ' ' | sed 's/== /\n== /g'; echo
for f in vif_f1 vif_g1; do GOW_VU1PKT_KCHECK=1 /root/vu1h/pktcheck_pkx "$P/vu1rec/$f.vifr" 2>&1 | grep -m4 "$ID (named)" | cut -c1-150; done
bash "$P/nat19/plain.sh" X=1
/root/vu1h/kself_pkx ${KN:-20000} 3 2>&1 | grep -E "differing|\[kself\]" | cut -c1-200 | tail -9
