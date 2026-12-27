#!/bin/bash
GD=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-gcov-dump
P='#root#gow2-switch-build#ps2xRuntime#CMakeFiles#ps2_runtime.dir#src#lib#ps2_vif1_interpreter.gcda'
for d in /root/pgo-chk/new /root/pgo-data /root/pgo-chk/m2; do $GD "$d/$P" | grep -o 'OBJECT_SUMMARY.*'; done
$GD -l "/root/pgo-chk/new/$P" | sed -n 1,16p | sed 's#.*gcda:##' | cut -c1-160
xxd "/root/pgo-chk/new/$P" | head -6
