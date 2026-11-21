#!/bin/bash
# gow2-nat33: sync + pktcheck on the three recordings with the run memo (GOW_VU1_MEMO33 bits), the memo / verify stats
H='/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'
[ "${NOSYNC:-0}" = 1 ] || bash '/mnt/c/Users/lovas/Claude/God Of War II/port/nat33/sync.sh' pktcheck > /root/vu1h/n33_m.log 2>&1 || { tail -30 /root/vu1h/n33_m.log; exit 1; }
for b in ${BITS:-0x13 0x1b}; do echo "#### GOW_VU1_MEMO33=$b $*"; env GOW_VU1_MEMO33=$b "$@" HN=${HN:-pkx33} TAILN=12 bash "$H/checkall.sh" 2>&1 | grep -E "^== |^runs [0-9]+:|VERIFY|memo runs" | sed -E 's/.*(memo33.*)/\1/' | cut -c1-400; done
