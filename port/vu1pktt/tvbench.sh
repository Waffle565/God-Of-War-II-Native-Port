# gow2-nat8: pkbench with the typed kernels on / off (GOW_VU1PKT_TV masks: 1 lit, 2 skin, 4 skin28, 8 unlit11)
for tv in ${MASKS:-0xff 0}; do echo "TV=$tv"; GOW_VU1PKT_TV=$tv bash '/mnt/c/Users/lovas/Claude/God Of War II/port/vu1pktt/bench.sh' ${RECS:-vif_f1 vif_g1 vif_g2} 2>&1 | grep -E '^(==|4 |5 |6 |33 |total)'; done
