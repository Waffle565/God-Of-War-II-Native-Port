#!/bin/bash
# gow2-iopn24: content-matched VU1 cost per run: profsum.py's gameplay segment (t=35-60 s, the same path every run),
# vu ms/f * 1000 / runs/f, plus the fight fps (fightsum.py). gow2-nat25: also the VIF us per run and the GSWorker job
# ms per frame (vu + vif) of the gameplay segment and of the fight segment (profsum's t=105-330 s).
# usage: gpvu.sh <run dir>...  (dirs holding log.txt)
T="$(cd "$(dirname "$0")" && pwd)"
for d in "$@"; do
  p=$(python -I "$T/profsum.py" "$d/log.txt")
  seg() { echo "$p" | grep -A2 "## $1" | awk -v n="$2" '/GSWorker/{for(i=1;i<=NF;i++){if($i=="job")j=$(i+1); if($i=="vu")vu=$(i+1); if($i=="vif")vf=$(i+1); if($i=="runs/f")rf=$(i+1)+0; if($i=="stream_wait")sw=$(i+1)}; if(rf>0) printf "%s vu %.3f vif %.3f us/run, worker %.2f ms/f (stream wait %.2f, runs/f %d)", n, vu*1000/rf, vf*1000/rf, j, sw, rf}'; }
  g=$(seg gameplay gameplay); fw=$(seg fight fightw)
  f=$(python -I "$T/fightsum.py" "$d/log.txt" | head -2 | tr '\n' ' ' | grep -o "fps avg [0-9.]*\|vu [0-9.]* us\|runs/frame [0-9]*" | tr '\n' ' ')
  echo "$d: $g | fight $f | $fw"
done
