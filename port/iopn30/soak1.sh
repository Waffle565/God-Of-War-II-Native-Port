#!/usr/bin/env bash
# gow2-iopn30: sequential soak (one game instance at a time: the user's PC limit). usage: soak1.sh <bin dir> <secs> <prefix> <n>
cd "$(dirname "$0")"
B="$(cd $1 && pwd)"; SECS=$2; P=$3; N=$4
for i in $(seq 1 $N); do
  df -h /c | tail -1 | awk '{print "C: free " $4}' >&2
  timeout $((SECS + 60)) bash run1.sh "$B" ${P}_$i $SECS 0 >/dev/null 2>&1
  bash sum.sh ${P}_$i
  echo "${P}_$i preempted_off>0: $(grep -ao 'preempted_off=[0-9]*' runs/${P}_$i/run.log | grep -vc '=0$') VPK native: $(grep -ac 'VPK header [0-9]* (native' runs/${P}_$i/run.log)"
  rm -f runs/${P}_$i/mc0/* runs/${P}_$i/mc1/* 2>/dev/null
done
echo SOAK_DONE
