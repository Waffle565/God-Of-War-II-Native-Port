#!/bin/bash
# gow2-vifnat: copy ext/PS2Recomp-vifnat to /root/g2vn, build the x86 replay harness vnx (-j1) + tools/vu1/pkt/vifnatcost.
# usage (WSL root): hbuild.sh   -> /root/vu1h/vifnatcost_vnx ; log /root/vu1h/sync_vnx.log
set -e
WT='/mnt/c/Users/lovas/Claude/God Of War II/ext/PS2Recomp-vifnat'
T='/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1'
mkdir -p /root/g2vn
rsync -rlc --delete --exclude .git --exclude dk_work --exclude out "$WT/" /root/g2vn/
touch /root/g2vn/ps2xRuntime/src/lib/vu/ps2_vu1_core.cpp
EXTRA=-maes JOBS=1 bash "$T/harness/build.sh" x86 vnx /root/g2vn /root/g2sw/inputs/vu1pregen/vu1n_generado > /root/vu1h/sync_vnx.log 2>&1 || { grep -E "error" /root/vu1h/sync_vnx.log | head; exit 1; }
bash "$T/pkt/build.sh" x86 vnx vifnatcost 2>&1 | grep -E "error|^-rwx" | head -20
sync; echo 1 > /proc/sys/vm/drop_caches
echo HBUILD_DONE
