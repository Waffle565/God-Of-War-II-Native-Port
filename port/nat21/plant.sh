#!/bin/bash
# gow2-nat21: planted errors in the /root/g2pk21 copy (not the worktree), harness pkx21 rebuilt, KCHECK pktcheck + kself;
# the next sync.sh restores the copy. usage (WSL root): plant.sh <a|b|c>
#   a: the lit layout's RGBA stream one qword off (-2 for -1)   b: the views' stride one qword too long
#   c: the sview check's batch start one qword late   d: tagX's store views one vertex late (b3 + V)
set -e
D=/root/g2pk21/ps2xRuntime/src/lib/vu
P='/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'
case $1 in
  a) sed -i 's/constexpr Layout kLitLayout{{1, -2, -1, 0}/constexpr Layout kLitLayout{{1, -2, -2, 0} \/* PLANT *\//' $D/ps2_vu1_pkt_stream.inl; F=$D/ps2_vu1_pkt_stream.inl ;;
  b) sed -i 's/base = d + b0 \* 16, stride = V \* 16;/base = d + b0 * 16, stride = (V + 1) * 16; \/\/ PLANT/' $D/ps2_vu1_pkt_stream.inl; F=$D/ps2_vu1_pkt_stream.inl ;;
  c) sed -i 's/uint32_t vtxLo() const { return base + nTags; }/uint32_t vtxLo() const { return base + nTags + 1u; } \/\/ PLANT/' $D/ps2_vu1_pkt_batch.inl; F=$D/ps2_vu1_pkt_batch.inl ;;
  d) sed -i 's/lo.bind(d, b3, V, n - 1, sv::kLitLayout);/lo.bind(d, b3 + V, V, n - 1, sv::kLitLayout); \/\/ PLANT/' $D/ps2_vu1_pkt_vtx.inl; F=$D/ps2_vu1_pkt_vtx.inl ;;
esac
grep -c PLANT $F
touch $D/ps2_vu1_core.cpp
JOBS=2 bash "$P/../harness/build.sh" x86 pkx21 /root/g2pk21 /root/g2sw/inputs/vu1pregen/vu1n_generado > /root/vu1h/sync_pkx21.log 2>&1
bash "$P/build.sh" x86 pkx21 pktcheck | tail -1; bash "$P/build.sh" x86 pkx21 kself | tail -1
for f in vif_f1 vif_g1 vif_g2; do
  GOW_VU1PKT_KCHECK=1 /root/vu1h/pktcheck_pkx21 "/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec/$f.vifr" > /root/vu1h/n21_pl.log 2>&1
  echo "== $f $(grep -a '^runs' /root/vu1h/n21_pl.log | cut -c100-220)"
  grep -ao 'kcheck-bad.*' /root/vu1h/n21_pl.log | cut -c1-200
done
/root/vu1h/kself_pkx21 20000 1 2>&1 | tail -1
