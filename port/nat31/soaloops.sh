#!/bin/bash
# gow2-nat31: the SoA loop (the one with the vector FDIV / the 4-lane SCVTF #15) of each buffered kernel's tagT (WSL). usage: soaloops.sh <elf>
D='/mnt/c/Users/lovas/Claude/God Of War II/port/nat31'
for f in 'tagT<vu1pkt::tv::Skin, vu1pkt::tv::tset::SetA>' 'tagT<vu1pkt::tv::Lit, vu1pkt::tv::tset::SetA>' 'tagT<vu1pkt::tv::Ad23T<false>, vu1pkt::tv::tset::SetA>' 'tagT<vu1pkt::tv::Ad23T<true>, vu1pkt::tv::tset::SetA>'; do
  echo -n "${f:17:12}: "; ELF=$1 bash "$D/dis.sh" "$f" > /dev/null; python3 "$D/loopdis.py" "${RX:-fdiv\s+v}"
done
