#!/bin/bash
# gow2-iopn42: per console run: SMPD fn 0b host time per call from the batch lines (w1410/33ec=<ms>/<calls>), windows t >= 105 s not separated (all lines)
for f in "$1"/run*/log.txt; do n=$(basename "$(dirname "$f")")
  grep -ao "w1410/33ec=[0-9.]*ms/[0-9]*" "$f" | sed 's/w1410\/33ec=//; s/ms\// /' | awk -v n=$n '{ms+=$1; c+=$2; k++} END{if(c) printf "%s: fn 0b %.1f us/call (%d lines, %d calls)\n", n, ms*1000/c, k, c}'
done
