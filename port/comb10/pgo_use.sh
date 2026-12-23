#!/bin/bash
# gow2-comb10 (WSL, root): the regenerated profile -> /root/pgo-data (the comb7 one kept as /root/pgo-data-c7), then the
# worker-only PGO USE build update_comb10 (build_bg.sh PGO=1: -j1 nice 19, recompiles the two PGO sources in comb10-ov).
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/comb10/pgo_use.sh"
G2="/mnt/c/Users/lovas/Claude/God Of War II"
set -e
[ -d /root/pgo-data-c7 ] || mv /root/pgo-data /root/pgo-data-c7
bash "$G2/port/pgo/merge.sh" "$G2/port/comb10/p1" "$G2/port/comb10/p2" "$G2/port/comb10/p3" > "$G2/port/comb10/merge.out" 2>&1
grep -q MERGE_DONE "$G2/port/comb10/merge.out"
PGO=1 bash "$G2/port/comb10/build_bg.sh" update_comb10
