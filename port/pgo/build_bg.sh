#!/bin/bash
# gow2-pgo: port/pgo/build_sw.sh <name> inside WSL in its own session (pgid /root/pgo_build.pgid), nice 19, JOBS ${JOBS:-2}.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- env PS2X_PGO=GEN bash ".../port/pgo/build_bg.sh" <name>
G2="/mnt/c/Users/lovas/Claude/God Of War II"
cd /root
BRANCH=${BRANCH:-gow2-pgo} JOBS=${JOBS:-2} setsid nice -n 19 bash "$G2/port/pgo/build_sw.sh" "$1" > "$G2/port/pgo/build_$1.log" 2>&1 &
echo $! > /root/pgo_build.pgid
wait
echo "EXIT $?" >> "$G2/port/pgo/build_$1.log"
