#!/bin/bash
# gow2-snd: summary of the console session (sess.sh): per run LOADCHK / ACCEPT / installed / readback lines, the CD judge
# ([cd-native] windows: reads, host_ms, max_ms, check bad; [cd-native-chk] DIFF lines), audio ([audio-stats] windows
# with missing_audible != 0, [audio-low]), IOP judge (irx_reached / failsoft max); gssum fight / gameplay fps of the s5
# runs (1b = update_snd1 GOW_CD_NATIVE=1, 1c = update_comb8); montages: grid per Load / movie run, pairs for s5.
cd "$(dirname "$0")"
for c in s1 s2 s3 s4 s5; do
  [ -f $c.log ] || continue
  echo "== $c"; grep -E "LOADCHK|ACCEPT|installed|readback|NOT VERIFIED|NOT FOUND|lock not held|^exit" $c.log
  cat $c/final_ls.txt 2>/dev/null | tr '\n' ' '; echo
  for r in $c/run*; do
    [ -f $r/log.txt ] || continue
    irx=$(grep -ao "irx_reached=[0-9]*" $r/log.txt | sed 's/.*=//' | sort -n | tail -1)
    fs=$(grep -ao "failsoft=[0-9]*" $r/log.txt | sed 's/.*=//' | sort -n | tail -1)
    aud=$(grep -a "\[audio-stats\]" $r/log.txt | grep -vc "missing_audible=0 ")
    echo "  ${r#*/}: irx max ${irx:-none} failsoft max ${fs:-none} | audio windows $(grep -ac '\[audio-stats\]' $r/log.txt), audible gaps $aud, audio-low $(grep -ac 'audio-low' $r/log.txt) | cd-native-chk DIFF $(grep -ac 'cd-native-chk' $r/log.txt) | states $(grep -ao 'game state [0-9]* -> [0-9]*' $r/log.txt | sed 's/game state //' | tr '\n' ' ')"
    grep -a "cd-native\]" $r/log.txt | awk '{r+=substr($3,7); h+=substr($5,9); m=(substr($6,8)>m?substr($6,8):m); l=$0} END {if (NR) printf "    cd-native %d windows: reads %d host_ms %.1f max_ms %.1f | last: %s\n", NR, r, h, m, l}'
    grep -a "cd-native-chk" $r/log.txt | head -3
  done
done
for r in s5/run1b* s5/run1c*; do [ -f $r/log.txt ] && python -I ../gpu11/gssum.py $r/log.txt 2>/dev/null | grep -E "fight|gameplay" | sed "s|^[^:]*:|${r#s5/}:|"; done
[ -d s1/runM ] && python ../comb8/grid.py s1_montage.jpg s1/runM 5 320
for c in s2 s3 s4; do [ -d $c/run3 ] && python ../comb8/grid.py ${c}_montage.jpg $c/run3 5 320; done
for s in "" _2 _3; do [ -d s5/run1b$s ] && [ -d s5/run1c$s ] && python ../spr3/montage.py s5_pair${s:-_1}_montage.jpg s5/run1b$s s5/run1c$s >/dev/null && echo "montage port/snd/s5_pair${s:-_1}_montage.jpg"; done
