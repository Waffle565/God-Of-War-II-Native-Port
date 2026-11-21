#!/usr/bin/env bash
# gow2-iopn30 (from iopn26): per run: 989 ERROR count, OUT OF DATA, last sema-9 count trend, fps avg, interpreted>0 windows
cd "$(dirname "$0")/runs"
for r in "$@"; do
  [ -f $r/run.log ] || continue
  e=$(grep -ac "989 ERROR" $r/run.log); o=$(grep -a "OUT OF DATA" $r/run.log | grep -o "DATA.*" | sort | uniq -c | tr -s ' ' | tr '\n' ';')
  s9=$(grep -a "^\[iop-sema\]" $r/run.log | grep -o " 9:[0-9]*" | tail -3 | tr '\n' ' ')
  f=$(grep -a "gow2-fps" $r/run.log | awk -F'fps=' '{split($2,a," "); s+=a[1]; n++} END{if(n) printf "%.1f", s/n}')
  it=$(grep -ao "interpreted=[0-9]*" $r/run.log | grep -vc "=0$")
  ma=$(grep -ao "missing_audible=[0-9]*" $r/run.log | grep -vc "=0$")
  first=$(grep -an "989 ERROR" $r/run.log | head -1 | cut -d: -f1); ft=""; [ -n "$first" ] && ft=$(head -n $first $r/run.log | grep -a "gow2-fps" | tail -1 | grep -o "t=[0-9.]*")
  echo "$r err=$e@$ft $o sema9:$s9 fps=$f interp>0=$it miss_aud>0=$ma"
done
