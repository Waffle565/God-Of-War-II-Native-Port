#!/usr/bin/env bash
# gpu-wk: interleaved KINDTIME runs of two builds (per-run cost per kind: steadier than ms/f across scene variance).
# usage: kab.sh <tag> <binA> <binB> <pairs>
cd "$(dirname "$0")/../.."
t=$1; A=$2; B=$3; N=$4
for i in $(seq 1 $N); do
  for s in A B; do
    d=$([ $s = A ] && echo $A || echo $B)
    BIN="$PWD/port/wk/$d" bash port/wk/prof.sh ${t}$s$i time GOW_VU1PKT_KINDTIME=1 | sed "s/^/${t}$s$i /"
    python port/wk/kcmp.py port/wk/runs/${t}$s$i/run.log | sed "s/^/${t}$s$i /"
  done
done
echo KAB_DONE
