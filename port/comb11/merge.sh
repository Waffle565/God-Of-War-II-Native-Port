#!/bin/bash
# perf-comb11 (WSL root): the GEN training runs' counters (port/comb11/runs/g*/run*/pgo/*.gcda) merged with devkitA64's
# gcov-tool (equal weights), then merged with the existing profile /root/pgo-data (update_comb10's, read only), into
# ${OUT:-/root/pgo-data-comb11} for MODE=USE. New runs first, the old profile last. usage: merge.sh <run dir> [...] (WSL paths)
set -euo pipefail
GT=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-gcov-tool
OUT=${OUT:-/root/pgo-data-comb11}; W=/root/pgo-merge-comb11; rm -rf $OUT $W; mkdir -p $W
k=0
for d in "$@"; do
  [ -d "$d/pgo" ] && ls "$d"/pgo/*.gcda >/dev/null 2>&1 || { echo "no counters in $d"; exit 1; }
  k=$((k + 1)); cp -r "$d/pgo" $W/r$k; echo "run $k: $d ($(ls "$d/pgo" | wc -l) files)"
done
cp -r $W/r1 $W/acc
for i in $(seq 2 $k); do $GT merge -o $W/acc2 $W/acc $W/r$i; rm -rf $W/acc; mv $W/acc2 $W/acc; done
echo "new runs merged: $(ls $W/acc | wc -l) files; + /root/pgo-data ($(ls /root/pgo-data | wc -l) files)"
$GT merge -o $W/all $W/acc /root/pgo-data
mv $W/all $OUT; rm -rf $W
ls $OUT | wc -l; du -sh $OUT
echo MERGE_DONE
