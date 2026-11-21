#!/usr/bin/env bash
# gow2-iopn23: rounds of parallel runs sharing one affinity mask. usage: batch.sh <affinity> <secs> <round tags...>
# each round: <tag>_nat (all native), <tag>_irx (stream threads IRX), <tag>_x1 (only 0x170e8 native) in parallel
cd "$(dirname "$0")"
B="$(cd ${BIN:-../iopn22/b1} && pwd)"; AFF=$1; SECS=$2; shift 2
for T in "$@"; do
  bash run1.sh "$B" ${T}_nat $SECS $AFF &
  sleep 7; bash run1.sh "$B" ${T}_irx $SECS $AFF GOW_NATIVE_SND_XFERTHREAD=0 GOW_NATIVE_SND_LOADTHREAD=0 GOW_NATIVE_SND_XFERINTR=0 &
  sleep 7; bash run1.sh "$B" ${T}_x1 $SECS $AFF GOW_NATIVE_SND_LOADTHREAD=0 GOW_NATIVE_SND_XFERINTR=0 &
  wait
  bash sum.sh ${T}_nat ${T}_irx ${T}_x1
done
echo BATCH_DONE
