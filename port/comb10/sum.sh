#!/bin/bash
# gow2-comb10 (copy of port/comb9/sum.sh; + the [cd-native] lines and c5 1y KCHECK): summary of the console session (sess.sh): per run LOADCHK / ACCEPT / installed
# md5 / readback lines, the IOP judge (max irx_reached / failsoft over the [IOP:native] windows, FAILSOFT lines), the VU1
# judge ([vu1-decl] lines with declined != 0), the [gs-natrz] line (on in every update_comb10 run, absent in update_comb8),
# game states (sessions: s1 p1-p3 GEN, s2 c1-c4 Loads + c5 1y KCHECK, s3 c6 / c7 fights); gssum fight / gameplay fps of the c6 / c7 runs (1b = update_comb10, 1c = update_comb8); montages: grid per
# Load run (../comb8/grid.py), side by side per fight pair (1b | 1c, ../spr3/montage.py).
cd "$(dirname "$0")"
for c in p1 p2 p3 c1 c2 c3 c4 c5 c6 c7; do
  [ -f $c.log ] || continue
  echo "== $c"; grep -E "LOADCHK|ACCEPT|installed|readback|NOT VERIFIED|NOT FOUND|lock not held|^exit" $c.log
  cat $c/final_ls.txt 2>/dev/null | tr '\n' ' '; echo
  for r in $c/run*; do
    [ -f $r/log.txt ] || continue
    irx=$(grep -ao "irx_reached=[0-9]*" $r/log.txt | sed 's/.*=//' | sort -n | tail -1)
    fs=$(grep -ao "failsoft=[0-9]*" $r/log.txt | sed 's/.*=//' | sort -n | tail -1)
    nd=$(grep -a "\[vu1-decl\]" $r/log.txt | wc -l); bad=$(grep -a "\[vu1-decl\]" $r/log.txt | grep -vc "declined 0 ")
    echo "  ${r#*/}: irx_reached max ${irx:-none} failsoft max ${fs:-none} | vu1-decl lines $nd, declined!=0 $bad | $(grep -ac 'IRX FAILSOFT' $r/log.txt) FAILSOFT lines | natrz: $(grep -ao 'native RZ mesh stages [a-z]*' $r/log.txt | sort | uniq -c | tr -s ' ' | tr '\n' ' ') | states $(grep -ao 'game state [0-9]* -> [0-9]*' $r/log.txt | sed 's/game state //' | tr '\n' ' ')"
    grep -a "\[vu1-decl\]" $r/log.txt | grep -v "declined 0 " | head -3
    grep -a "\[cd-native" $r/log.txt | tail -2
    grep -a "\[vu1pkt-part-memo\]" $r/log.txt | tail -1
    grep -a "IRX FAILSOFT" $r/log.txt | head -3
  done
done
[ -f c5/run1y/log.txt ] && { echo "c5 1y KCHECK:"; grep -a "vu1pkt-k\]" c5/run1y/log.txt | sed 's/ differs.*//' | sort | uniq -c; grep -a "vu1pkt-part-memo\]" c5/run1y/log.txt | tail -1; }
for c in c6 c7; do for r in $c/run1b* $c/run1c*; do [ -f $r/log.txt ] && python -I ../gpu11/gssum.py $r/log.txt 2>/dev/null | grep -E "fight|gameplay" | sed "s|^[^:]*:|$c/${r#$c/}:|"; done; done
for c in c1 c2 c3 c4; do [ -d $c/run3 ] && python ../comb8/grid.py ${c}_montage.jpg $c/run3 5 320 && echo "montage port/comb10/${c}_montage.jpg"; done
for s in "" _2 _3; do [ -d c6/run1b$s ] && [ -d c6/run1c$s ] && python ../spr3/montage.py c6_pair${s:-_1}_montage.jpg c6/run1b$s c6/run1c$s >/dev/null && echo "montage port/comb10/c6_pair${s:-_1}_montage.jpg"; done
[ -d c7/run1b ] && [ -d c7/run1c ] && python ../spr3/montage.py c7_pair_montage.jpg c7/run1b c7/run1c >/dev/null && echo "montage port/comb10/c7_pair_montage.jpg"
[ -d c5/run1y ] && python ../comb8/grid.py c5_montage.jpg c5/run1y 5 320 >/dev/null && echo "montage port/comb10/c5_montage.jpg"
