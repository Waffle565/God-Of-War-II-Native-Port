#!/bin/bash
# gow2-nat28: __aarch64_read_tp calls (TLS: an out-of-line call on the Switch) per hot worker function of an ELF
E=${ELF:-/root/elf_update_nat25d.elf}; B=/opt/devkitpro/devkitA64/bin
$B/aarch64-none-elf-nm -C -n --defined-only $E | grep -E " [tTwW] " > /tmp/n27nm.txt
for pat in 'vu1pkt::runUnlit<5>' 'vu1pkt::runUnlit<2>' 'vu1pkt::runUnlit<4>' 'vu1pkt::runUnlit<11>' 'vu1pkt::runKind' 'vu1pktGameRun' 'vu1pktGameWalk' 'tv::tset::pathA(' 'tv::tset::pro(' 'tagT<vu1pkt::tv::Skin, ' 'tagT<vu1pkt::tv::Lit, ' 'cull::strip<true>' 'tpart::run(' 'processVIF1Data' 'd3::verticesColDiv'; do
  l=$(grep -n -m1 -F -- "$pat" /tmp/n27nm.txt | cut -d: -f1); [ -z "$l" ] && { echo "$pat: -"; continue; }
  set -- $(sed -n "${l}p;$((l+1))p" /tmp/n27nm.txt | awk '{print "0x"$1}')
  $B/aarch64-none-elf-objdump -d --no-show-raw-insn --start-address=$1 --stop-address=$2 $E > /tmp/n27d.txt
  echo "$pat: insns $(grep -c '^ *[0-9a-f]*:' /tmp/n27d.txt) read_tp $(grep -c '__aarch64_read_tp' /tmp/n27d.txt) bl $(grep -cE '\sbl\s' /tmp/n27d.txt)"
done
