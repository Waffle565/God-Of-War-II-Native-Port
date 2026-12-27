#!/bin/bash
# perf-comb11 (WSL root): the profile for MODE=USE: gcov-tool merge OLD (/root/pgo-data) first, NEW (the training runs,
# merged) second (an object whose function set changed then keeps NEW's file whole), then ps2_vu1_core.gcda replaced by
# gcda_merge.py (NEW's functions + OLD's counts where the checksums match). usage: merge2.sh <run dir> [...] (WSL paths)
set -euo pipefail
GT=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-gcov-tool; H="/mnt/c/Users/lovas/Claude/God Of War II/port/comb11"
OUT=${OUT:-/root/pgo-data-comb11}; W=/root/pgo-merge-comb11; rm -rf $OUT $W; mkdir -p $W
k=0
for d in "$@"; do k=$((k + 1)); cp -r "$d/pgo" $W/r$k; echo "run $k: $d ($(ls "$d/pgo" | wc -l) files)"; done
cp -r $W/r1 $W/acc
for i in $(seq 2 $k); do $GT merge -o $W/acc2 $W/acc $W/r$i 2>/dev/null; rm -rf $W/acc; mv $W/acc2 $W/acc; done
$GT merge -o $W/all /root/pgo-data $W/acc 2>&1 | grep -a "mismatched profiles" | sed 's/.*lib#//' || true
P='#root#gow2-switch-build#ps2xRuntime#CMakeFiles#ps2_runtime.dir#src#lib#vu#ps2_vu1_core.gcda'
python3 "$H/gcda_merge.py" "$W/acc/$P" "/root/pgo-data/$P" "$W/all/$P"
mv $W/all $OUT; rm -rf $W; ls $OUT | wc -l; du -sh $OUT
echo MERGE_DONE
