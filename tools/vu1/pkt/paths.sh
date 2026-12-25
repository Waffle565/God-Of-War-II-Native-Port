#!/bin/bash
# gow2-pkt: runLit path histogram (paths.cpp) of an nrun kind on recordings. usage (WSL root): paths.sh <kind> [recordings...]
REC='/mnt/d/Claude Archive/GoW-Archive/gow2/port/vu1rec' # recordings moved to D: 2026-12-25 (docs/storage.md); skip.pnach stays in port/vu1rec
k=$1; shift
[ $# -eq 0 ] && set -- par_f1 rec_a rec_b rec_g1 rec_g2 rec_g3 rec_g4 rec_live rec_hw
for r in "$@"; do
  echo "== $r"
  /root/vu1h/paths_pkx "$REC/$r.rec" $k | sort -rn | cut -c1-${W:-220} | head -${N:-12}
done
