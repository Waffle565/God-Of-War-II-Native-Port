#!/bin/bash
# gow2-nat11: pkbench (x86) of the typed decoders with the typed clip tags on / off (GOW_VU1PKT_TV bit 32768), A B A B
cd "/mnt/c/Users/lovas/Claude/God Of War II" || exit 1
for tv in 0xffff 0x7fff 0xffff 0x7fff; do
  echo "TV=$tv"
  GOW_VU1PKT_TV=$tv /root/vu1h/pkbench_pkx port/vu1rec/${1:-vif_g1}.vifr 6000 ${2:-3} 2>&1 | grep -E '^ *(3|11) |total' | head -4
done
