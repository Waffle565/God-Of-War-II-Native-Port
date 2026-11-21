# gow2-nat8: the typed decoders' generic nmisc::loop calls by loopKind (KCHECK stats)
for f in ${@:-vif_f1 vif_g1 vif_g2}; do echo "== $f"; GOW_VU1PKT_KCHECK=1 /root/vu1h/pktcheck_${HN:-pkx} "/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/$f.vifr" 2>&1 | grep -o 'kcheck-bad.*'; done
