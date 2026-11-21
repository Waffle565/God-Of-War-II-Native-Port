#!/usr/bin/env bash
# gow2-iopn25: ERROR-55 soak: rounds of 5 parallel all-native runs. usage: soak.sh <secs> <round tags...>
cd "$(dirname "$0")"
B="$(cd ${BIN:-b1} && pwd)"; SECS=$1; shift
for T in "$@"; do
  for i in 1 2 3 4 5; do bash run1.sh "$B" ${T}_$i $SECS 0 $EXTRA & sleep 5; done
  wait
  bash sum.sh ${T}_1 ${T}_2 ${T}_3 ${T}_4 ${T}_5
  for i in 1 2 3 4 5; do echo "${T}_$i preempted_off>0: $(grep -ao 'preempted_off=[0-9]*' runs/${T}_$i/run.log | grep -vc '=0$')"; done
done
echo SOAK_DONE
