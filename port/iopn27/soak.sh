#!/usr/bin/env bash
# gow2-iopn27 (from iopn26): soak: rounds of 3 parallel runs (silent, minimized). usage: soak.sh <secs> <round tags...>  (BIN=dir, EXTRA env)
cd "$(dirname "$0")"
B="$(cd ${BIN:-b1} && pwd)"; SECS=$1; shift
for T in "$@"; do
  for i in 1 2 3; do bash run1.sh "$B" ${T}_$i $SECS ${AFF:-0} $EXTRA & sleep 5; done
  wait
  bash sum.sh ${T}_1 ${T}_2 ${T}_3
  for i in 1 2 3; do echo "${T}_$i preempted_off>0: $(grep -ao 'preempted_off=[0-9]*' runs/${T}_$i/run.log | grep -vc '=0$') ev:$(grep -ac 'snd-ev' runs/${T}_$i/run.log)"; done
done
echo SOAK_DONE
