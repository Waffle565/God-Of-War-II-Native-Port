#!/bin/bash
cd '/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'
bash sync.sh pktcheck 2>&1 | grep -E "error|FAILED" | head
PKT_DBG=1 /root/vu1h/pktcheck_pkx '/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/vif_f1.vifr' 2>&1 | grep "^K" | sort | uniq -c | sort -rn | head -20
