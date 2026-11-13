#!/bin/bash
# gow2-gpu1: the qword lines of one differing run. usage: pk3.sh <rec> <run> [VAR=val ...]
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
f=$1; r=$2; shift 2
env "$@" PKT_SHOW=100000 /root/vu1h/pktcheck_${HN:-pkxgpu} "$R/$f.vifr" 2>&1 | awk -v r="run $r " 'index($0,r)==1 && /kind/ {p=1; print; next} p && /^  qw/ {print; n++; if (n>12) exit; next} p && !/^  qw/ {exit}' | cut -c1-200
