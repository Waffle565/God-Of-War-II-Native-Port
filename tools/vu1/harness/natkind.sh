#!/bin/bash
# gow2-nat: how many records of each recording a given nrun kind takes (GOW_VU1N_REPLAY_FAMKIND + FAMOUT), written to
# /root/g2nat/k<kind>_<rec>.rec. usage (WSL root): natkind.sh <harness> <kind> [recordings...]
h=$1; k=$2; shift 2
REC='/mnt/d/Claude Archive/GoW-Archive/gow2/port/vu1rec' # recordings moved to D: 2026-12-25 (docs/storage.md); skip.pnach stays in port/vu1rec
[ $# -eq 0 ] && set -- par_f1 rec_a rec_b rec_g1 rec_g2 rec_g3 rec_g4 rec_live rec_hw
mkdir -p /root/g2nat
for r in "$@"; do
  o=/root/g2nat/k${k}_$r.rec
  GOW_VU1N_REPLAY_FAMS=3f GOW_VU1N_REPLAY_FAMKIND=$k GOW_VU1N_REPLAY_FAMOUT=$o "$h" "$REC/$r.rec" >/dev/null 2>&1
  echo "$r kind $k: $(( $(stat -c %s $o) / 32800 )) records (approx)"
done
