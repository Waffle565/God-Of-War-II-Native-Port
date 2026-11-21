#!/bin/bash
# gow2-nat31: instruction / q-spill counts of the hot worker functions (dis.sh on ELF)
cd "/mnt/c/Users/lovas/Claude/God Of War II/port/nat31"
for p in "tagT<vu1pkt::tv::Skin, vu1pkt::tv::tset::SetA>" "tagT<vu1pkt::tv::Lit, vu1pkt::tv::tset::SetA>" "clipTagsT<vu1pkt::tv::tset::SetA>" "tpart::run(" "tset::tagT(" "d3::verticesColDiv" "tset::pathA(" "tset::pro("; do
  echo "== $p"; bash dis.sh "$p" | head -1; echo "  sp-q $(grep -cE '(ldr|str|ldp|stp)\s+q[0-9]+.*sp' /tmp/n27dis.txt)"
done
