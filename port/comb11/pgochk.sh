#!/bin/bash
# perf-comb11 (WSL root): which profile the merged ps2_vu1_core / ps2_vif1_interpreter .gcda came from (md5 + size of the
# new runs' merge, the old /root/pgo-data, the merged /root/pgo-data-comb11).
GT=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-gcov-tool
R="/mnt/c/Users/lovas/Claude/God Of War II/port/comb11/runs"; W=/root/pgo-chk; rm -rf $W; mkdir -p $W
cp -r "$R/g01_P/runTp/pgo" $W/a
$GT merge -o $W/ab $W/a "$R/g02_Q/runTp/pgo" >/dev/null 2>&1
$GT merge -o $W/new $W/ab "$R/g03_p/run3/pgo" >/dev/null 2>&1
P='#root#gow2-switch-build#ps2xRuntime#CMakeFiles#ps2_runtime.dir#src#lib#'
for f in "vu#ps2_vu1_core.gcda" "ps2_vif1_interpreter.gcda"; do
  for d in $W/new /root/pgo-data /root/pgo-data-comb11 "$R/g02_Q/runTp/pgo"; do
    echo "$f $(md5sum < "$d/$P$f" | cut -c1-10) $(stat -c %s "$d/$P$f") $d"; done
done
