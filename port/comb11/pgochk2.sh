#!/bin/bash
# perf-comb11 (WSL root): function checksums (gcov-dump) of ps2_vu1_core.gcda: new runs vs old vs both merge orders.
GT=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-gcov-tool; GD=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-gcov-dump
W=/root/pgo-chk; P='#root#gow2-switch-build#ps2xRuntime#CMakeFiles#ps2_runtime.dir#src#lib#vu#ps2_vu1_core.gcda'
ls $GD >/dev/null || exit 1
rm -rf $W/m1 $W/m2
$GT merge -o $W/m1 $W/new /root/pgo-data >/dev/null 2>&1
$GT merge -o $W/m2 /root/pgo-data $W/new >/dev/null 2>&1
sig() { $GD "$1/$P" 2>/dev/null | grep -o "FUNCTION ident=[0-9]*, lineno_checksum=0x[0-9a-f]*, cfg_checksum=0x[0-9a-f]*" | sed "s/.*ident=//" | sort; }
sig $W/new > $W/s_new; sig /root/pgo-data > $W/s_old; sig $W/m1 > $W/s_m1; sig $W/m2 > $W/s_m2
wc -l $W/s_new $W/s_old $W/s_m1 $W/s_m2 | head -4
echo "m1 vs new differ: $(comm -3 $W/s_new $W/s_m1 | wc -l)   m2 vs new differ: $(comm -3 $W/s_new $W/s_m2 | wc -l)   old vs new: $(comm -3 $W/s_new $W/s_old | wc -l)"
for m in m1 m2; do $GD "$W/$m/$P" 2>/dev/null | grep OBJECT_SUMMARY | sed "s/.*OBJECT/$m OBJECT/"; done; $GD "/root/pgo-data/$P" | grep OBJECT_SUMMARY | sed 's/.*OBJ/old OBJ/'
