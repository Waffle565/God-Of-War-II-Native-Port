#!/bin/bash
# gow2-meshcpu (copy of port/spr2/build_bg.sh, BRANCH from env, default gow2-spr2): run port/mile/build_sw.sh <name> inside WSL in its own session (pgid saved for pause/resume), nice 19, JOBS 1.
G2="/mnt/c/Users/lovas/Claude/God Of War II"
cd /root
BRANCH=${BRANCH:-gow2-meshcpu} JOBS=1 setsid nice -n 19 bash "$G2/port/mile/build_sw.sh" "$1" > "$G2/port/meshcpu/build_$1.log" 2>&1 &
echo $! > /root/meshcpu_build.pgid
wait
echo "EXIT $?" >> "$G2/port/meshcpu/build_$1.log"
