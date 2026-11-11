#!/bin/bash
# gow2-nat2 (WSL root): the 71 a34398dc test records (non-family records of the fight / gameplay recordings) in one file,
# exactness on the given harness, and a block / JR profile (GOW_VU1N_BLOCKPROF, dispatch edges only).
# usage: prof.sh <harness> [records file]
h=${1:-/root/vu1h/g2nat}
D='/mnt/c/Users/lovas/Claude/God Of War II/port/a343/rec'
R=${2:-/root/g2nat/a343_71.rec}
[ -s "$R" ] || cat "$D"/nf_par_f1.rec "$D"/nf_rec_g1.rec "$D"/nf_rec_g2.rec "$D"/nf_rec_g3.rec "$D"/nf_rec_g4.rec "$D"/nf_rec_hw.rec "$D"/nf_rec_live.rec > "$R"
"$h" "$R" 2>&1 | tail -1
GOW_VU1N_DIRECT=0 GOW_VU1N_TRACES=0 GOW_VU1N_BLOCKPROF=/root/g2nat/a343c.prof "$h" "$R" 2>&1 | tail -1
