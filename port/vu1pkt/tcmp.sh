#!/bin/bash
# gow2-pkt3: pktcheck wall time, typed decoders vs every run through runFamily (x86, includes the oracle)
R="/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/${1:-vif_g2}.vifr"
cd /root/vu1h
for m in 0 1 0 1; do
  s=$(date +%s%N)
  if [ "$m" = 1 ]; then GOW_VU1PKT_NOTYPED=1 ./pktcheck_pkx "$R" >/dev/null 2>&1; else ./pktcheck_pkx "$R" >/dev/null 2>&1; fi
  echo "notyped=$m $(( ($(date +%s%N) - s) / 1000000 )) ms"
done
