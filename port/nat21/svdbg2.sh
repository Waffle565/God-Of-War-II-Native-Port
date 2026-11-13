#!/bin/bash
# gow2-nat21: the first sview misses (SVDBG=1, KCHECK) on the pkx21b harness (no build). usage (WSL root): svdbg2.sh [recording]
SVDBG=1 GOW_VU1PKT_KCHECK=1 /root/vu1h/pktcheck_pkx21b "/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/${1:-vif_f1}.vifr" > /root/vu1h/n21_sv2.log 2>&1
grep -a '^\[sview\]' /root/vu1h/n21_sv2.log | head -8
