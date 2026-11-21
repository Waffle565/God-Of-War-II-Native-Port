#!/usr/bin/env bash
# gow2-iopn33 (from iopn30): sequential soak (one game instance at a time). usage: soak1.sh <bin dir> <secs> <prefix> <n> [ENV=V ...]
cd "$(dirname "$0")"
B="$(cd $1 && pwd)"; SECS=$2; P=$3; N=$4; shift 4
for i in $(seq 1 $N); do
  free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 10 ] && { echo "C: < 10 GB, stop"; break; }
  timeout $((SECS + 60)) bash run1.sh "$B" ${P}_$i $SECS 0 "$@" >/dev/null 2>&1
  bash sum.sh ${P}_$i
  L=runs/${P}_$i/run.log
  echo "${P}_$i irx_windows>0: $(grep -ao 'instructions native=[0-9]*' $L | grep -vc '=0$') irx_sum: $(grep -ao 'instructions native=[0-9]*' $L | cut -d= -f2 | awk '{s+=$1} END{print s+0}') windows: $(grep -ac 'instructions native=' $L) VPK native: $(grep -ac "VPK header [0-9]* (native" $L) irx_reached: $(grep -ao "irx_reached=[0-9]*" $L | tail -1) lockw: $(grep -a "snd989-batch] batches" $L | tail -1 | grep -o "lock waits.*") waits: $(grep -a 'snd989-req\] ' $L | tail -1 | grep -o 'blocked:.*') preempted_off>0: $(grep -ao 'preempted_off=[0-9]*' $L | grep -vc '=0$')"
  rm -f runs/${P}_$i/mc0/* runs/${P}_$i/mc1/* runs/${P}_$i/card.ps2 2>/dev/null
done
echo SOAK_DONE
