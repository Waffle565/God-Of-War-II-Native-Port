#!/bin/bash
# gow2-gpu2: the w-only differing packet qwords: their position in the packet (qw offset mod 4 relative to ...) and values
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
f=$1; shift
cd /root
env "$@" PKT_SHOW=100000 /root/vu1h/pktcheck_${HN:-pkxgpu} "$R/$f.vifr" 2>&1 | awk -v SM=${SM:-0} '/kind/ && /^run / {hdr=$0} /^  qw/ { if ($4==$10 && $5==$11 && $6==$12) { n++; if (n<=12 && (!SM || (strtonum("0x"$4)<256 && strtonum("0x"$5)<256 && strtonum("0x"$6)<256))) {print hdr; print} } }' | cut -c1-200
