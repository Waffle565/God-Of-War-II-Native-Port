#!/usr/bin/env bash
# gow2-iopn23: shadow (all IRX oracle) + native runs (+ optional extra native runs), in parallel, LIBSD trace on, event log on
# usage: pair21.sh <bin dir> <tag> [secs] [extra native runs]
cd "$(dirname "$0")"
B="$(cd "$1" && pwd)"; T=$2; S=${3:-195}; X=${4:-0}
export TRACE=1 GOW_SND_EVLOG=1
bash run1.sh "$B" ${T}_shadow $S 0 GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1 GOW_NATIVE_SMPD=0 GOW_SMPD_SHADOW=1 &
sleep 20; bash run1.sh "$B" ${T}_nat $S 0 &
for i in $(seq 1 $X); do sleep 7; TRACE=0 bash run1.sh "$B" ${T}_n$i $S 0 & done
wait; echo PAIR_DONE
