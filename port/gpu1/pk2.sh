#!/bin/bash
# gow2-gpu1: one pktcheck run with env; usage: pk2.sh <rec> [VAR=val ...]   (output filtered)
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
f=$1; shift
env "$@" /root/vu1h/pktcheck_${HN:-pkxgpu} "$R/$f.vifr" 2>&1 | grep -vE '^  qw' | head -${N:-40} | cut -c1-230
