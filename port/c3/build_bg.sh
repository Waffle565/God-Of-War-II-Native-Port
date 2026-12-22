#!/bin/bash
# gow2-c3: port/c3/build_sw.sh <name> inside WSL in its own session (pgid /root/c3_build.pgid), nice 19, JOBS ${JOBS:-2}.
G2="/mnt/c/Users/lovas/Claude/God Of War II"
cd /root
BRANCH=${BRANCH:-gow2-c3} JOBS=${JOBS:-2} setsid nice -n 19 bash "$G2/port/c3/build_sw.sh" "$1" > "$G2/port/c3/build_$1.log" 2>&1 &
echo $! > /root/c3_build.pgid
wait
echo "EXIT $?" >> "$G2/port/c3/build_$1.log"
