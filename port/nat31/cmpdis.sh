#!/bin/bash
# gow2-nat31: instruction / q-register stack access counts of the buffered kernels' tagT in two ELFs (WSL). usage: cmpdis.sh <elfA> <elfB>
D='/mnt/c/Users/lovas/Claude/God Of War II/port/nat31/dis.sh'
for f in 'tagT<vu1pkt::tv::Skin, vu1pkt::tv::tset::SetA>' 'tagT<vu1pkt::tv::Lit, vu1pkt::tv::tset::SetA>' 'tagT<vu1pkt::tv::Ad23T<false>, vu1pkt::tv::tset::SetA>' 'tagT<vu1pkt::tv::Ad23T<true>, vu1pkt::tv::tset::SetA>'; do
  for e in "$@"; do
    s=$(ELF=$e bash "$D" "$f" | head -1)
    echo "${f:5:22} ${e##*/}: $s q-stack $(grep -cE '(ldr|str|ldp|stp)\s+q[0-9]+.*\[sp' /tmp/n27dis.txt) fdiv.4s $(grep -c 'fdiv\s*v' /tmp/n27dis.txt)"
  done
done
