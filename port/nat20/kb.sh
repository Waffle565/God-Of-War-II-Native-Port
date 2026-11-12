#!/bin/bash
# gow2-nat20: from pk.sh's logs: carry poisoned count, kcheck-bad line, runs line
for f in vif_f1 vif_g1 vif_g2; do
  echo "== $f $(grep -ao 'carry poisoned [0-9]*' /root/vu1h/n20_$f.log) | $(grep -ao 'kcheck-bad.*' /root/vu1h/n20_$f.log | cut -c1-120) | $(grep -a '^runs' /root/vu1h/n20_$f.log | grep -o 'packets differ [0-9]*, carried state after differs [0-9]*')"
done
