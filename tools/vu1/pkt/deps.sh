#!/bin/bash
# gow2-pkt: carried-state map (deps.cpp) of nrun kinds on par_f1 -> /root/g2pkd/deps<kind>.txt, plus a per-qword summary
# (components merged). usage (WSL root): deps.sh <kind> [kind ...]   (DEPS_PKONLY=1: GIF packets only, output deps<kind>p.txt)
REC='/mnt/d/Claude Archive/GoW-Archive/gow2/port/vu1rec' # recordings moved to D: 2026-12-25 (docs/storage.md); skip.pnach stays in port/vu1rec
mkdir -p /root/g2pkd
for k in "$@"; do
  /root/vu1h/deps_pkx "$REC/par_f1.rec" "$REC/par_f1.mask" $k > /root/g2pkd/deps$k${DEPS_PKONLY:+p}.txt
  head -3 /root/g2pkd/deps$k${DEPS_PKONLY:+p}.txt | cut -c1-600
  # per qword: max runs over its components, the top writer
  awk 'NR>3 { split($3,a,"."); key=$1" "a[1]; if ($5>m[key]) { m[key]=$5; w[key]=$6" "$7" "$8 } ; if (!(key in o)) { o[key]=++n; ks[n]=key } }
       END { for (i=1;i<=n;i++) printf "%s:%d %s | ", ks[i], m[ks[i]], w[ks[i]]; print "" }' /root/g2pkd/deps$k${DEPS_PKONLY:+p}.txt | cut -c1-3000
done
