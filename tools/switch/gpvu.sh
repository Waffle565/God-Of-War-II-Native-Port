#!/bin/bash
# gow2-iopn24: content-matched VU1 cost per run: profsum.py's gameplay segment (t=35-60 s, the same path every run),
# vu ms/f * 1000 / runs/f, plus the fight fps (fightsum.py). usage: gpvu.sh <run dir>...  (dirs holding log.txt)
T="$(cd "$(dirname "$0")" && pwd)"
for d in "$@"; do
  g=$(python -I "$T/profsum.py" "$d/log.txt" | grep -A2 "## gameplay" | awk '/GSWorker/{for(i=1;i<=NF;i++){if($i=="vu")vu=$(i+1); if($i=="runs/f")rf=$(i+1)}; printf "gameplay vu %.3f us/run (runs/f %s)", vu*1000/rf, rf}')
  f=$(python -I "$T/fightsum.py" "$d/log.txt" | head -2 | tr '\n' ' ' | grep -o "fps avg [0-9.]*\|vu [0-9.]* us\|runs/frame [0-9]*" | tr '\n' ' ')
  echo "$d: $g | fight $f"
done
