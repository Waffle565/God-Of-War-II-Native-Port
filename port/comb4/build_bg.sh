#!/bin/bash
# gow2-comb4 (copy of port/mipmesh/build_bg.sh): port/mile/build_sw.sh <name> for ext gow2-comb4 (= gow2-mipmesh 049f764
# + gow2-ram 318391f) inside WSL in its own session, nice 19, JOBS 2 (PC fully ours, coordinator 2026-12-22). Uses the mile private copies (last built: update_mip2).
G2="/mnt/c/Users/lovas/Claude/God Of War II"
cd /root
BRANCH=${BRANCH:-gow2-comb4} JOBS=2 setsid nice -n 19 bash "$G2/port/mile/build_sw.sh" "$1" > "$G2/port/comb4/build_$1.log" 2>&1 &
echo $! > /root/comb4_build.pgid
wait
echo "EXIT $?" >> "$G2/port/comb4/build_$1.log"
