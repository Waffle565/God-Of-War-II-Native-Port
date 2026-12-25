#!/bin/bash
# gow2-pkt2: reccheck over the replay recordings. usage (WSL root): reccheck.sh <kinds> [recordings...]  (ARCH=arm: pka via qemu)
REC='/mnt/d/Claude Archive/GoW-Archive/gow2/port/vu1rec' # recordings moved to D: 2026-12-25 (docs/storage.md); skip.pnach stays in port/vu1rec
k=$1; shift
[ $# -eq 0 ] && set -- par_f1 rec_a rec_b rec_g1 rec_g2 rec_g3 rec_g4 rec_live rec_hw
B=/root/vu1h/reccheck_${HN:-pkx}
[ "${ARCH:-x86}" = arm ] && B="qemu-aarch64 /root/vu1h/reccheck_${HN:-pka}"
for r in "$@"; do
  echo "== $r"
  $B "$REC/$r.rec" $k
done
