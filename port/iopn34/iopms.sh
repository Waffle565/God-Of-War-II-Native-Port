#!/bin/bash
# gow2-iopn34: per console run: fight fps (fightsum.py), the EE thread's iop_ms per 5 s ([gow-perf]) and the IOP run
# loop's own time ([IOP:native] time total), both averaged over the windows from t >= 105 s (the pad script's fight)
G2="/c/Users/lovas/Claude/God Of War II"
for f in "$1"/run*/log.txt; do n=$(basename "$(dirname "$f")")
  fs=$(python -I "$G2/tools/switch/fightsum.py" "$f" 2>/dev/null | grep -io "fps avg [0-9.]*" | head -1)
  im=$(grep -a "^\[gow-perf\]\|IOP:native\] instructions" "$f" | awk '/gow-perf/{for(i=1;i<=NF;i++){split($i,a,"="); if(a[1]=="t")t=a[2]; if(a[1]=="iop_ms")v=a[2]} if(t>=105){s+=v;n++}} /IOP:native/{if(t>=105){match($0,/time total=[0-9]+/); x=substr($0,RSTART+11,RLENGTH-11); s2+=x; n2++}} END{if(n) printf "iop_ms %.0f, native total %.0f (%d windows)", s/n, (n2?s2/n2:0), n}')
  sk=$(grep -a "IOP:thread\] window" "$f" | tail -1 | grep -o "skipped [0-9]*")
  echo "$n: [$fs] $im $sk"
done
