#!/bin/bash
# gow2-nat28: sync (own worktree) + x86 pkx28 (pktcheck, kself); KCHECK counts / bad of the strip ids per recording, plain
# pktcheck (no KCHECK: the shipped flow), kself N. usage (WSL root): chk.sh [env...]   (KN cases, default 30000)
P='/mnt/c/Users/lovas/Claude/God Of War II/port'
[ $# -gt 0 ] && export "$@"
df -h /mnt/c | tail -1 | awk '{print "C: free " $4}'
bash "$P/nat28/sync.sh" pktcheck kself > /root/vu1h/n27_c.log 2>&1 || { tail -20 /root/vu1h/n27_c.log; exit 1; }
HN=pkx28 bash "$P/nat17/kc.sh" 2>&1 | grep -oE "== .*|(rstrip|rpass2|rpro|r1120|strip|poly|pass2|nodiv|rnodiv) [0-9/]+|kcheck-bad[ 0-9]*|\[vu1pkt-k\].{0,160}|packets differ [0-9]+, carried state after differs [0-9]+" | tr '\n' ' ' | sed 's/== /\n== /g'; echo
HN=pkx28 bash "$P/nat19/plain.sh"
/root/vu1h/kself_pkx28 ${KN:-30000} ${KSEED:-5} 2>&1 | grep -E "differing|\[kself\]" | tail -6 | cut -c1-400
