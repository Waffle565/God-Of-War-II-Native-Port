#!/bin/bash
# gow2-rz: port/rz/build_sw.sh <name> inside WSL in its own session (pgid /root/rz_build.pgid), nice 19, JOBS ${JOBS:-2}.
G2="/mnt/c/Users/lovas/Claude/God Of War II"
cd /root
BRANCH=${BRANCH:-gow2-rz} JOBS=${JOBS:-1} setsid nice -n 19 bash "$G2/port/rz/build_sw.sh" "$1" > "$G2/port/rz/build_$1.log" 2>&1 &
echo $! > /root/rz_build.pgid
wait
echo "EXIT $?" >> "$G2/port/rz/build_$1.log"
sync; echo 1 > /proc/sys/vm/drop_caches # (coordinator RAM rule 2026-12-22: free the WSL page cache after every build)
