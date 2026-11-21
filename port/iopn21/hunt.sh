#!/usr/bin/env bash
# gow2-iopn21: underrun hunt: rounds of N parallel native runs (event log on, no trace); usage: hunt.sh <bin> <tag> <N> <rounds> [ENV...]
cd "$(dirname "$0")"
B="$(cd "$1" && pwd)"; T=$2; N=$3; R=$4; shift 4
for k in $(seq 1 $R); do
  for i in $(seq 1 $N); do GOW_SND_EVLOG=1 bash run1.sh "$B" ${T}_${k}_$i 195 0 "$@" & sleep 5; done
  wait
  for i in $(seq 1 $N); do d=runs/${T}_${k}_$i; e=$(grep -ac "989 ERROR" $d/run.log); echo "${T}_${k}_$i err=$e dumps=$(grep -ac 'snd-ev\] dump' $d/run.log)"; [ "$e" = 0 ] && rm -f $d/card.ps2; done
done
echo HUNT_DONE
