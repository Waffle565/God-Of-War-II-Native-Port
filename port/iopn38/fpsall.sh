#!/bin/bash
# gow2-iopn38: per run: mean fps ([gs-hw-present] full= / 5) over every window from the 23rd on (~t >= 110 s: the fight)
for f in "$1"/run*/log.txt; do n=$(basename "$(dirname "$f")")
  grep -a "^\[gs-hw-present\]" "$f" | sed 's/.*full=\([0-9]*\).*/\1/' | awk -v n=$n 'NR>=23{s+=$1/5; k++} END{if(k) printf "%s: fps(win>=23) %.1f (%d windows)\n", n, s/k, k}'
done
