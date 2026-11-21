#!/bin/bash
# gow2-nat34: memotest over recordings. usage (WSL root): memo.sh [env...]  (RECS="vif_f1 ...")
[ $# -gt 0 ] && export "$@"
R="/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec"
for r in ${RECS:-vif_f1 vif_g1 vif_g2}; do echo "== $r"; /root/vu1h/${PROG:-memotest}_${HN:-pkx34} "$R/$r.vifr" $MAXR 2>/dev/null | cut -c1-${CUT:-2500}; done
