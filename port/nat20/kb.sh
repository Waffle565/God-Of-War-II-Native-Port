#!/bin/bash
# gow2-nat20: from pk.sh's logs: carry poisoned count, kcheck-bad line, runs line
for f in vif_f1 vif_g1 vif_g2; do
  echo "== $f $(grep -ao 'carry poisoned [0-9]*' /root/vu1h/n20_$f.log) | $(grep -ao 'kcheck-bad.*' /root/vu1h/n20_$f.log | cut -c1-120) | $(grep -a '^runs' /root/vu1h/n20_$f.log | grep -o 'packets differ [0-9]*, carried state after differs [0-9]*')"
done
# the sum of the kcheck-bad counts per stream
for f in vif_f1 vif_g1 vif_g2; do grep -ao 'kcheck-bad[ 0-9]*' /root/vu1h/n20_$f.log | awk -v f=$f '{s=0; for(i=2;i<=NF;i++) s+=$i; print f, "kcheck-bad sum", s}'; done
