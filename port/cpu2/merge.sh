#!/bin/bash
# cpu2 (copy of port/pgo/merge.sh, own output folder: /root/pgo-data stays update_comb10's profile): merges every console run's counters (port/pgo/<session>/run*/pgo/*.gcda, pulled by console_hw_pgo.sh)
# into ${OUT:-/root/pgo-data-cpu2} with devkitA64's gcov-tool (equal weights), for PS2X_PGO=USE PS2X_PGO_DIR=/root/pgo-data-cpu2.
# usage: merge.sh <session dir> [<session dir> ...]   (WSL paths)
set -euo pipefail
GT=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-gcov-tool
OUT=${OUT:-/root/pgo-data-cpu2}; rm -rf $OUT /root/pgo-merge; mkdir -p /root/pgo-merge
k=0
for s in "$@"; do for d in "$s"/run*/pgo; do
  [ -d "$d" ] && ls "$d"/*.gcda >/dev/null 2>&1 || continue
  k=$((k + 1)); cp -r "$d" /root/pgo-merge/r$k; echo "run $k: $d ($(ls "$d" | wc -l) files)"
done; done
[ $k -ge 1 ] || { echo "no runs"; exit 1; }
cp -r /root/pgo-merge/r1 /root/pgo-merge/acc
for i in $(seq 2 $k); do
  $GT merge -o /root/pgo-merge/acc2 /root/pgo-merge/acc /root/pgo-merge/r$i
  rm -rf /root/pgo-merge/acc; mv /root/pgo-merge/acc2 /root/pgo-merge/acc
done
mv /root/pgo-merge/acc $OUT; rm -rf /root/pgo-merge
ls $OUT | wc -l; ls $OUT | head -3
echo MERGE_DONE
