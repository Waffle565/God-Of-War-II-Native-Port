#!/bin/bash
# gow2-nat34: sync + x86 reccheck all (as fullcheck.sh). usage (WSL root): rec.sh
H='/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'
bash '/mnt/c/Users/lovas/Claude/God Of War II/port/nat34/sync.sh' reccheck > /root/vu1h/n34_r.log 2>&1 || { tail -30 /root/vu1h/n34_r.log; exit 1; }
HN=pkx34 GOW_VU1PKT_FAMILY=1 bash "$H/reccheck.sh" all 2>&1 | grep -E 'kind' | awk '{ if ($0 !~ /packets differ 0, carried differ 0/) print "FAIL " $0; n++ } END { print "reccheck lines " n }' | cut -c1-200 | tail -8
