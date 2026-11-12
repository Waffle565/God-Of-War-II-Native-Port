#!/bin/bash
# gow2-nat20: planted errors in the /root/g2pk20 copy (not the worktree), harness pkx20 rebuilt, poisoned check, then re-synced.
# usage (WSL root): plant.sh <a|b>   a: CarryK not put back; b: the end of the run also poisons carried qw 100 / 300.w
set -e
F=/root/g2pk20/ps2xRuntime/src/lib/vu/ps2_vu1_pkt_carry.inl
P='/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'
case $1 in
  a) sed -i 's/            word = kv;/            (void)kv; \/\/ PLANT/' $F ;;
  b) sed -i 's/        w\[i\] = carryPoison(i);/        w[i] = carryPoison(i);\n    m.carry.in0.q[100][1] ^= 1u, m.carry.hdr0.mat[38][3] ^= 0x80000000u; \/\/ PLANT/' $F ;;
esac
grep -c PLANT $F
touch /root/g2pk20/ps2xRuntime/src/lib/vu/ps2_vu1_core.cpp
JOBS=2 bash "$P/../harness/build.sh" x86 pkx20 /root/g2pk20 /root/g2sw/inputs/vu1pregen/vu1n_generado > /root/vu1h/sync_pkx20.log 2>&1
bash "$P/build.sh" x86 pkx20 pktcheck | tail -1; bash "$P/build.sh" x86 pkx20 reccheck | tail -1
bash '/mnt/c/Users/lovas/Claude/God Of War II/port/nat20/chk.sh' GOW_VU1PKT_CARRYPOISON=1 | grep -E "^== |^runs|FAIL|reccheck" | cut -c1-200
