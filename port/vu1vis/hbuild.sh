#!/bin/bash
# gow2-vu1vis: x86 replay harness "vis_x" (tools/vu1/harness) from a private copy of ext/PS2Recomp-vu1vis's ps2xRuntime
# (/root/g2vis_h), 1 compile at a time; log /root/vu1h/build_vis.log
set -e
WT='/mnt/c/Users/lovas/Claude/God Of War II/ext/PS2Recomp-vu1vis'
G2='/mnt/c/Users/lovas/Claude/God Of War II'
mkdir -p /root/g2vis_h
rsync -rlc --delete --exclude .git "$WT/ps2xRuntime/" /root/g2vis_h/ps2xRuntime/
touch /root/g2vis_h/ps2xRuntime/src/lib/vu/ps2_vu1_core.cpp
EXTRA="${EXTRA:--maes -mpclmul}" JOBS=1 nice -n 19 bash "$G2/tools/vu1/harness/build.sh" ${ARCH:-x86} ${HN:-vis_x} /root/g2vis_h /root/g2sw/inputs/vu1pregen/vu1n_generado > /root/vu1h/build_vis.log 2>&1 || { tail -20 /root/vu1h/build_vis.log; exit 1; }
grep -E "error" /root/vu1h/build_vis.log | head; ls -la /root/vu1h/${HN:-vis_x}
sync; echo 1 > /proc/sys/vm/drop_caches
echo HBUILD_DONE
