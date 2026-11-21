#!/bin/bash
# gow2-nat31: loops.py for the buffered kernels' tagT in an ELF (WSL). usage: kloops.sh <elf>
D='/mnt/c/Users/lovas/Claude/God Of War II/port/nat31'
for f in 'tagT<vu1pkt::tv::Skin, vu1pkt::tv::tset::SetA>' 'tagT<vu1pkt::tv::Lit, vu1pkt::tv::tset::SetA>' 'tagT<vu1pkt::tv::Ad23T<false>, vu1pkt::tv::tset::SetA>' 'tagT<vu1pkt::tv::Ad23T<true>, vu1pkt::tv::tset::SetA>'; do
  echo "== ${f:5:22}"; ELF=$1 bash "$D/dis.sh" "$f" > /dev/null; python3 "$D/loops.py" ${MIN:-40}
done
