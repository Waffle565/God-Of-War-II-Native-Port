#!/bin/bash
# gow2-nat19: KCHECK named-run counts (rpro / rclip / r1120 / seta / runa) + kcheck-bad, plain pktcheck, kself N
P='/mnt/c/Users/lovas/Claude/God Of War II/port'
bash "$P/nat17/kc.sh" "$@" 2>&1 | grep -oE "== .*|(rpro|rclip|r1120|seta|runa|ctags|ctail) [0-9/]+|kcheck-bad[ 0-9]*|\[vu1pkt-k\].{0,160}" | tr '\n' ' ' | sed 's/== /\n== /g'; echo
bash "$P/nat19/plain.sh" "$@"
/root/vu1h/kself_pkx ${KN:-30000} ${KSEED:-5} 2>&1 | grep -E "differing|\[kself\]" | tail -4 | grep -oE "\[kself\] [a-z0-9]+ (it|:).{0,120}|rclip [0-9]+|rpro [0-9]+|differing.*" | sort -u
