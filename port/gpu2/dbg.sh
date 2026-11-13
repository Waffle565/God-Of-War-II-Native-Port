#!/bin/bash
# gow2-gpu2: pktcheck with env, stderr lines matching a pattern into /root/vu1h/dbg_<rec>.txt. usage: dbg.sh <rec> <pattern> [VAR=val ...]
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
f=$1; pat=$2; shift 2
cd /root
env "$@" /root/vu1h/pktcheck_${HN:-pkxgpu} "$R/$f.vifr" > /root/vu1h/dbg_o.txt 2>&1
grep -E "$pat" /root/vu1h/dbg_o.txt > /root/vu1h/dbg_$f.txt
grep -E '^runs [0-9]+:|packets differ|gpu-vtx-pk' /root/vu1h/dbg_o.txt | cut -c1-250
wc -l < /root/vu1h/dbg_$f.txt
