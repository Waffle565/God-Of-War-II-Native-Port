#!/bin/bash
# gow2-clip: rebuild the x86 tools (2 jobs) and pktcheck the three VIF streams (+ reccheck all with "rec")
cd '/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'
free -g | sed -n 2p
bash sync.sh pktcheck reccheck pkbench 2>&1 | grep -vE "^-rwx" | tail -20
TAILN=12 bash checkall.sh 2>&1 | grep -E "^==|^runs|micro|by kind|differ by|vu1pkt\]|^ *[0-9]+:"
[ "$1" = rec ] && GOW_VU1PKT_FAMILY=1 bash reccheck.sh all 2>&1 | grep -iE "^==|differ|total" | grep -vE "packets differ 0, carried differ 0" | head -60
echo CHK_DONE
