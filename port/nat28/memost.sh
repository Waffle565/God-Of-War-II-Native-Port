#!/bin/bash
# gow2-nat28: pktcheck's grpmemo line (set-up memo calls / hits) per recording. usage (WSL root): memost.sh [HN]
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'
for f in ${F:-vif_f1 vif_g1 vif_g2}; do echo "== $f $(/root/vu1h/pktcheck_${1:-pkx28} "$R/$f.vifr" 2>&1 | grep -oE "grpmemo.{0,110}" | tail -1)"; done
