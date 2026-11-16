#!/bin/bash
# gow2-par1: x86 replay harness "par1x" from a private copy of ext worktree PS2Recomp-par1 (/root/g2par1), 1 compile at a time
set -e
WT='/mnt/c/Users/lovas/Claude/God Of War II/ext/PS2Recomp-par1'
G2='/mnt/c/Users/lovas/Claude/God Of War II'
mkdir -p /root/g2par1
rsync -rlc --delete --exclude .git --exclude dk_work "$WT/" /root/g2par1/
touch /root/g2par1/ps2xRuntime/src/lib/vu/ps2_vu1_core.cpp
JOBS=1 bash "$G2/tools/vu1/harness/build.sh" ${ARCH:-x86} ${HN:-par1x} /root/g2par1 /root/g2sw/inputs/vu1pregen/vu1n_generado > /root/vu1h/build_par1.log 2>&1 || { tail -20 /root/vu1h/build_par1.log; exit 1; }
grep -E "error" /root/vu1h/build_par1.log | head; ls -la /root/vu1h/${HN:-par1x}
echo HBUILD_DONE
