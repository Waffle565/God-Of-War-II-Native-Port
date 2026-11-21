#!/bin/bash
# gow2-nat25: pkbench build + A/B (parse + unpack, typed) vs base, then full check both arches with CARRYPOISON
P='/mnt/c/Users/lovas/Claude/God Of War II/port/nat25'
cp /root/vu1h/pkbench_pkx25 /root/vu1h/pkbench_pkx25w 2>/dev/null; bash "$P/sync.sh" pkbench > /root/vu1h/n25_s1.log 2>&1 || { tail -5 /root/vu1h/n25_s1.log; exit 1; }
for i in 1 2; do for b in pkbench_pkx25base pkbench_pkx25w pkbench_pkx25; do for f in vif_f1 vif_g1 vif_g2; do
  echo "$b $f $(taskset -c 2 /root/vu1h/$b "/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/$f.vifr" 6000 1 2>&1 | grep -E 'parse|^total' | tr '\n' ' ')"
done; done; done
bash "$P/full.sh" both GOW_VU1PKT_CARRYPOISON=1
echo STEP2_DONE
