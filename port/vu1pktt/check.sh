#!/bin/bash
# gow2-pktt: pktcheck on the three VIF streams + reccheck all on the nine records (x86, or ARCH=arm through qemu)
cd '/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'
TAILN=9 bash checkall.sh 2>&1 | grep -E "^==|^runs|micro|by kind|differ by"
[ "$1" = rec ] && GOW_VU1PKT_FAMILY=1 bash reccheck.sh all 2>&1 | grep -iE "^==|differ|total" | head -40
