#!/bin/bash
# gow2-comb8: summary of the console session (sess.sh): per run LOADCHK / ACCEPT / installed md5 / readback lines, the
# IOP judge (max irx_reached / failsoft over the [IOP:native] windows, FAILSOFT lines), the VU1 judge ([vu1-decl] lines
# with declined != 0), game states; gssum fight / gameplay fps of the c5 runs (1b = update_comb8, 1c = update_comb7);
# montages: grid per Load run, side by side per fight pair (1b | 1c).
cd "$(dirname "$0")"
for c in c1 c2 c3 c4 c5; do
  [ -f $c.log ] || continue
  echo "== $c"; grep -E "LOADCHK|ACCEPT|installed|readback|NOT VERIFIED|NOT FOUND|lock not held|^exit" $c.log
  cat $c/final_ls.txt 2>/dev/null | tr '\n' ' '; echo
  for r in $c/run*; do
    [ -f $r/log.txt ] || continue
    irx=$(grep -ao "irx_reached=[0-9]*" $r/log.txt | sed 's/.*=//' | sort -n | tail -1)
    fs=$(grep -ao "failsoft=[0-9]*" $r/log.txt | sed 's/.*=//' | sort -n | tail -1)
    nd=$(grep -a "\[vu1-decl\]" $r/log.txt | wc -l); bad=$(grep -a "\[vu1-decl\]" $r/log.txt | grep -vc "declined 0 ")
    echo "  ${r#*/}: irx_reached max ${irx:-none} failsoft max ${fs:-none} | vu1-decl lines $nd, declined!=0 $bad | $(grep -ac 'IRX FAILSOFT' $r/log.txt) FAILSOFT lines | states $(grep -ao 'game state [0-9]* -> [0-9]*' $r/log.txt | sed 's/game state //' | tr '\n' ' ')"
    grep -a "\[vu1-decl\]" $r/log.txt | grep -v "declined 0 " | head -3
    grep -a "IRX FAILSOFT\|\[switch\].*emc" $r/log.txt | head -3
  done
done
for r in c5/run1b* c5/run1c*; do [ -f $r/log.txt ] && python -I ../gpu11/gssum.py $r/log.txt 2>/dev/null | grep -E "fight|gameplay" | sed "s|^[^:]*:|${r#c5/}:|"; done
for c in c1 c2 c3 c4; do [ -d $c/run3 ] && python grid.py ${c}_montage.jpg $c/run3 5 320; done
for s in "" _2 _3; do [ -d c5/run1b$s ] && [ -d c5/run1c$s ] && python ../spr3/montage.py c5_pair${s:-_1}_montage.jpg c5/run1b$s c5/run1c$s >/dev/null && echo "montage port/comb8/c5_pair${s:-_1}_montage.jpg"; done
