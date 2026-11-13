#!/bin/bash
# gow2-nat22 (experiment): the first pass's register file with itop = the run's ITOP (VU1State r{} leaves 0, which the
# polygon clipper's xitop reads) on a second copy /root/g2pk22b (harness pkx22b), plain pktcheck. usage (WSL root): itop.sh
set -e
H='/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1'
rsync -rlc --delete /root/g2pk22/ /root/g2pk22b/
F=/root/g2pk22b/ps2xRuntime/src/lib/vu/ps2_vu1_pkt.inl
grep -c 'r.vf\[0\]\[3\] = 1.0f;' $F
sed -i '0,/        r.vf\[0\]\[3\] = 1.0f;/s//        r.vf[0][3] = 1.0f;\n        r.itop = in.itop; \/\/ EXPERIMENT/' $F
grep -n 'EXPERIMENT' $F
touch /root/g2pk22b/ps2xRuntime/src/lib/vu/ps2_vu1_core.cpp
JOBS=2 bash "$H/harness/build.sh" x86 pkx22b /root/g2pk22b /root/g2sw/inputs/vu1pregen/vu1n_generado > /root/vu1h/sync_pkx22b.log 2>&1
bash "$H/pkt/build.sh" x86 pkx22b pktcheck 2>&1 | grep -E "error|^-rwx" | head -3
HN=pkx22b bash '/mnt/c/Users/lovas/Claude/God Of War II/port/nat19/plain.sh'
for f in vif_g1 vif_g2; do GOW_VU1PKT_KCHECK=1 /root/vu1h/pktcheck_pkx22b "/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/$f.vifr" 2>&1 | grep -E "^runs" | grep -oE "packets differ [0-9]+, carried state after differs [0-9]+"; done
