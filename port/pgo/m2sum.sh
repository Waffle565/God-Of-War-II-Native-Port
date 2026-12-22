#!/bin/bash
# gow2-pgo2: summary of console session m2 (con5.sh): fight / gameplay fps + thread ms/f per run (gssum), ACCEPT / SD /
# readback lines, the KCHECK kernels of 1y, montage (worker-only PGO 1b vs comb7 1c). usage: m2sum.sh [out dir, default m2]
cd "$(dirname "$0")"; O=${1:-m2}
grep -E "ACCEPT|readback|NOT VERIFIED|installed (test|test2|default)" $O.log
cat $O/final_ls.txt 2>/dev/null
for d in $O/run1b* $O/run1c*; do python -I ../gpu11/gssum.py $d/log.txt 2>/dev/null | grep -E "fight|gameplay" | sed "s|^[^:]*:|${d#$O/}:|"; done
[ -f $O/run1y/log.txt ] && { echo "1y KCHECK:"; grep -a "vu1pkt-k\]" $O/run1y/log.txt | sed 's/ differs.*//' | sort | uniq -c; }
python ../spr3/montage.py ${O}_montage.jpg $O/run1b $O/run1c >/dev/null 2>&1 && echo "montage port/pgo/${O}_montage.jpg"
python ../spr3/montage.py ${O}_montage_y.jpg $O/run1y $O/run1c_2 >/dev/null 2>&1 && echo "montage port/pgo/${O}_montage_y.jpg"
