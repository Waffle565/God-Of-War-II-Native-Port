#!/bin/bash
# gow2-nat30: sync (own worktree -> /root/g2pk30) + x86 harness pkx30 + pktcheck KCHECK (fast loop). usage (WSL root): quick.sh [env...]
H='/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'
[ $# -gt 0 ] && export "$@"
bash '/mnt/c/Users/lovas/Claude/God Of War II/port/nat30/sync.sh' pktcheck > /root/vu1h/n27_q.log 2>&1 || { tail -30 /root/vu1h/n27_q.log; exit 1; }
HN=pkx30 TAILN=12 GOW_VU1PKT_KCHECK=1 bash "$H/checkall.sh" 2>&1 | grep -E "^== |^runs [0-9]+:|kcheck-bad|carried qw differing|packets differ by|vu1pkt-sv" | sed -E 's/kernels .*kcheck-bad/kcheck-bad/' | cut -c1-300 | head -40
