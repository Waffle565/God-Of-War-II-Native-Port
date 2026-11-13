#!/bin/bash
# gow2-nat21: plant c, then full.sh both (CARRYPOISON), then SVSTATS + x86 bench. usage (WSL root): all.sh > log
P='/mnt/c/Users/lovas/Claude/God Of War II/port/nat21'
free -g | sed -n 2p; df -h /mnt/c | tail -1
bash "$P/plantall.sh" ${PLANTS:-c}
bash "$P/full.sh" both GOW_VU1PKT_CARRYPOISON=1
bash "$P/svstats.sh"
[ -n "$NOBENCH" ] && { echo ALL_DONE; exit 0; }
bash '/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt/build.sh' x86 pkx21 pkbench | tail -1
bash "$P/bench.sh" vif_f1; bash "$P/bench.sh" vif_g2
echo ALL_DONE
