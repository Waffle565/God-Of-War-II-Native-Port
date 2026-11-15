#!/bin/bash
# gow2-gpu6: replay harness (x86) from ext/PS2Recomp-gpu6 -> /root/vu1h/h_gpu6 (WSL root). usage: harness.sh
set -e
WT='/mnt/c/Users/lovas/Claude/God Of War II/ext/PS2Recomp-gpu6'
H='/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/harness'
D=/root/g2gpu6
mkdir -p $D
rsync -rlc --delete --exclude .git --exclude out --exclude dk_work "$WT/" $D/
touch $D/ps2xRuntime/src/lib/vu/ps2_vu1_core.cpp
JOBS=1 bash "$H/build.sh" x86 h_gpu6 $D /root/g2sw/inputs/vu1pregen/vu1n_generado > /root/vu1h/h_gpu6_build.log 2>&1 || true
grep -E " error|^-rwx" /root/vu1h/h_gpu6_build.log | head -10
