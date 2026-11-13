#!/bin/bash
# gow2-nat28: disassemble the first function whose demangled name matches $1 in ELF (default the nat28a ELF); prints a summary
E=${ELF:-/root/elf_update_nat28a.elf}; B=/opt/devkitpro/devkitA64/bin
l=$($B/aarch64-none-elf-nm -C -n --defined-only $E | grep -E " [tTwW] " | grep -n -m1 -- "$1" | cut -d: -f1)
a=$($B/aarch64-none-elf-nm -C -n --defined-only $E | grep -E " [tTwW] " | sed -n "${l}p;$((l+1))p" | awk '{print "0x"$1}' | tr '\n' ' ')
set -- $a
$B/aarch64-none-elf-objdump -d --no-show-raw-insn --start-address=$1 --stop-address=$2 $E > /tmp/n27dis.txt
echo "insns $(grep -c '^ *[0-9a-f]*:' /tmp/n27dis.txt)  tpidr $(grep -c tpidr /tmp/n27dis.txt)  fdiv $(grep -c fdiv /tmp/n27dis.txt) bl $(grep -cE '\sbl\s' /tmp/n27dis.txt)"
grep -E '\sbl\s' /tmp/n27dis.txt | sed 's/.*bl\s*//' | sort | uniq -c | sort -rn | head -8
