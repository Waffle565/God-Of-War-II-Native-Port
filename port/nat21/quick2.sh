#!/bin/bash
# gow2-nat21: quick.sh on a second copy (/root/g2pk21b, harness pkx21b: while full.sh holds g2pk21) + kself. usage (WSL root): quick2.sh [env...]
H='/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'
[ $# -gt 0 ] && export "$@"
D=/root/g2pk21b HN=pkx21b bash '/mnt/c/Users/lovas/Claude/God Of War II/port/nat21/sync.sh' pktcheck kself > /root/vu1h/n21_q2.log 2>&1 || { tail -30 /root/vu1h/n21_q2.log; exit 1; }
HN=pkx21b TAILN=12 GOW_VU1PKT_KCHECK=1 bash "$H/checkall.sh" 2>&1 | grep -E "^== |^runs [0-9]+:|kcheck-bad" | sed -E 's/.*(kernels .*)/\1/' | cut -c1-700
/root/vu1h/kself_pkx21b 100000 1 2>&1 | tail -2 | cut -c1-600
