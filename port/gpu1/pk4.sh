#!/bin/bash
# gow2-gpu1: differing packet qwords by lanes: how many differ only in w. usage: pk4.sh <rec> [VAR=val ...]
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
f=$1; shift
env "$@" PKT_SHOW=100000 /root/vu1h/pktcheck_${HN:-pkxgpu} "$R/$f.vifr" 2>&1 | awk '/^  qw/ { if ($4==$10 && $5==$11 && $6==$12) { w++; k[(strtonum("0x"$4)>255||strtonum("0x"$5)>255||strtonum("0x"$6)>255)?"normal-like":"small-lanes"]++; if (w<=3) print } else { o++; if (o<=5) print } } END { for (x in k) print x, k[x]; print "qwords differing only in w:", w+0, "in xyz:", o+0 }'
