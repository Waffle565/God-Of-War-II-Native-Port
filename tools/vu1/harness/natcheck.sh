#!/bin/bash
# gow2-nat: exactness check of every family (and the native blocks for what no family takes) on all recordings.
# usage (WSL root): natcheck.sh <harness> [recordings...]; writes the non-family records to /root/g2nat/nf_<rec>.rec
h=$1; shift
REC='/mnt/d/Claude Archive/GoW-Archive/gow2/port/vu1rec' # recordings moved to D: 2026-12-25 (docs/storage.md); skip.pnach stays in port/vu1rec
[ $# -eq 0 ] && set -- par_f1 rec_a rec_b rec_g1 rec_g2 rec_g3 rec_g4 rec_live rec_hw
mkdir -p /root/g2nat
for r in "$@"; do
  echo "== $r"
  GOW_VU1N_REPLAY_FAMS=3f GOW_VU1N_REPLAY_NONFAM=1 GOW_VU1N_REPLAY_NFOUT=/root/g2nat/nf_$r.rec "$h" "$REC/$r.rec" 2>&1 |
    grep -E 'records,|replay-fam\] (mask|fam)|replay-nf' | tail -9 | cut -c1-700
done
