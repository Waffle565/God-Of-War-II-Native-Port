#!/bin/bash
# gow2-nat21: x86 speed of the typed decoders, stream views on (default) / off (GOW_VU1PKT_TV2 bit 1 clear: the flat
# addressing), A B A B on pkbench_pkx21 (build: tools/vu1/pkt/build.sh x86 pkx21 pkbench). usage (WSL root): bench.sh [recording]
R="/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/${1:-vif_f1}.vifr"
for m in on off on off; do
  [ $m = on ] && T=0xFFFFFFFFFFFFFFFF || T=0xFFFFFFFFFFFFFFFD
  echo "== $m $(GOW_VU1PKT_TV2=$T /root/vu1h/pkbench_pkx21 "$R" 6000 5 2>&1 | grep -E '^total' | awk '{printf "%s | ", $0}' | cut -c1-600)"
done
