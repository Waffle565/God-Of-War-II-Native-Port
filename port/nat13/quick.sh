#!/bin/bash
# gow2-nat13: sync + x86 harness build + pktcheck KCHECK only (fast loop). usage (WSL root): quick.sh [extra programs]
H='/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'
bash "$H/sync.sh" pktcheck "$@" > /root/vu1h/nat13_q.log 2>&1 || { tail -30 /root/vu1h/nat13_q.log; exit 1; }
grep -E "error" /root/vu1h/nat13_q.log | head
TAILN=12 GOW_VU1PKT_KCHECK=1 bash "$H/checkall.sh" 2>&1 | grep -E "^== |^runs [0-9]+:|vu1pkt-k|kcheck-bad|carried qw differing|packets differ by" | sed -E 's/kernels .*kcheck-bad/kcheck-bad/' | head -40
