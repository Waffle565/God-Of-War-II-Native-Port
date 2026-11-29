#!/bin/bash
# gow2-ram: port/ram/build_sw.sh <name> inside WSL in its own session (pgid in /root/ram_build.pgid), nice 19, JOBS 1.
G2="/mnt/c/Users/lovas/Claude/God Of War II"
cd /root
JOBS=1 setsid nice -n 19 bash "$G2/port/ram/build_sw.sh" "$1" > "$G2/port/ram/build_$1.log" 2>&1 &
echo $! > /root/ram_build.pgid
wait
echo "EXIT $?" >> "$G2/port/ram/build_$1.log"
