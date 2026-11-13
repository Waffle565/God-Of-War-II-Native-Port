#!/bin/bash
# gow2-nat20: planted error in the named header fields (pathA's lcm[1] read from lcm[2]; pathAOp, the oracle, unchanged),
# in the /root/g2pk20 copy, x86 harness pkx20, KCHECK. usage (WSL root): plant2.sh
set -e
F=/root/g2pk20/ps2xRuntime/src/lib/vu/ps2_vu1_pkt_setup.inl
P='/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'
sed -i 's/                a.lcm\[1\] = ldv(H.lcm\[1\]);/                a.lcm[1] = ldv(H.lcm[2]); \/\/ PLANT/' $F
grep -c PLANT $F
touch /root/g2pk20/ps2xRuntime/src/lib/vu/ps2_vu1_core.cpp
JOBS=2 bash "$P/../harness/build.sh" x86 pkx20 /root/g2pk20 /root/g2sw/inputs/vu1pregen/vu1n_generado > /root/vu1h/sync_pkx20.log 2>&1
bash "$P/build.sh" x86 pkx20 pktcheck | tail -1
bash '/mnt/c/Users/lovas/Claude/God Of War II/port/nat20/pk.sh' GOW_VU1PKT_KCHECK=1 GOW_VU1PKT_CARRYPOISON=1 >/dev/null
for f in vif_f1 vif_g1 vif_g2; do echo "$f $(grep -a '^runs' /root/vu1h/n20_$f.log | grep -o 'packets differ [0-9]*') $(grep -ao '\[vu1pkt-k\] [a-z0-9]* differs' /root/vu1h/n20_$f.log | sort | uniq -c | head -3 | tr '\n' ' ')"; done
