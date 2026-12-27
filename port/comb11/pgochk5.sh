#!/bin/bash
# perf-comb11 (WSL root): gcda_merge.py round trip (NEW parsed and written alone = byte-identical?) + the merged file dumps
GD=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-gcov-dump; H="/mnt/c/Users/lovas/Claude/God Of War II/port/comb11"
P='#root#gow2-switch-build#ps2xRuntime#CMakeFiles#ps2_runtime.dir#src#lib#vu#ps2_vu1_core.gcda'
python3 -c "
import sys; sys.path.insert(0, '$H'); import gcda_merge as g
h, s, f = g.parse('/root/pgo-chk/new/$P'); g.write('/root/pgo-chk/rt.gcda', h, s, f)"
cmp /root/pgo-chk/rt.gcda "/root/pgo-chk/new/$P" && echo "ROUNDTRIP IDENTICAL"
