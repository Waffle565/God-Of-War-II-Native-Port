#!/bin/bash
# gow2-partgpu (copy of port/partgpu/build_bg.sh): run port/mile/build_sw.sh <name> inside WSL in its own session (pgid saved for pause/resume), nice 19, JOBS 1.
G2="/mnt/c/Users/lovas/Claude/God Of War II"
cd /root
BRANCH=${BRANCH:-gow2-partgpu} JOBS=${JOBS:-2} setsid nice -n 19 bash "$G2/port/mile/build_sw.sh" "$1" > "$G2/port/partgpu/build_$1.log" 2>&1 &
echo $! > /root/partgpu_build.pgid
wait
echo "EXIT $?" >> "$G2/port/partgpu/build_$1.log"
