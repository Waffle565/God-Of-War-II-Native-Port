#!/bin/bash
# gow2-pgo: summary of console session m1 (con3.sh): fight / gameplay fps + thread ms/f per run (gssum), ACCEPT / SD /
# readback lines, the KCHECK kernels that differ in 1y, the VU1 replay line of R, montages (PGO 1b vs default Pb, non-PGO 1c vs Pb).
cd "$(dirname "$0")"
grep -E "ACCEPT|readback|NOT VERIFIED|replay:|installed (test|test2|default)" m1.log
cat m1/final_ls.txt 2>/dev/null
for d in m1/run1b* m1/run1c* m1/runPb*; do python -I ../gpu11/gssum.py $d/log.txt 2>/dev/null | grep -E "fight|gameplay" | sed "s|^[^:]*:|${d#m1/}:|"; done
[ -f m1/run1y/log.txt ] && { echo "1y KCHECK:"; grep -a "vu1pkt-k\]" m1/run1y/log.txt | sed 's/ differs.*//' | sort | uniq -c; }
[ -f m1/runR/log.txt ] && grep -a "vu1n-replay" m1/runR/log.txt | tail -2
python ../spr3/montage.py m1_montage_pgo.jpg m1/run1b m1/runPb >/dev/null 2>&1 && echo "montage port/pgo/m1_montage_pgo.jpg"
python ../spr3/montage.py m1_montage_c7.jpg m1/run1c m1/runPb_2 >/dev/null 2>&1 && echo "montage port/pgo/m1_montage_c7.jpg"
