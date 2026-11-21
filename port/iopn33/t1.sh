#!/usr/bin/env bash
# gow2-iopn33 task 1: lock-wait A/B with IRX threads (contention), then the native soak
cd "$(dirname "$0")"
for v in ${VS:-1 2}; do
  timeout 220 bash run1.sh "$(pwd)/b1" ${P:-mix}_lw$v 150 0 ${XENV:-GOW_NATIVE_SND_REQTHREAD=0 GOW_NATIVE_SND_FILLTHREAD=0} GOW_NATIVE_LOCKWAIT=$v >/dev/null 2>&1
  L=runs/${P:-mix}_lw$v/run.log
  echo "${P:-mix}_lw$v: $(grep -a '\[snd989-batch\] batches' $L | tail -1 | sed 's/.*whole/whole/')"
  echo "  stops: $(grep -a 'by decline line' $L | tail -1 | sed 's/.*by decline line://')"
  bash sum.sh ${P:-mix}_lw$v
done
echo T1_DONE
