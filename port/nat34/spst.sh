#!/bin/bash
# gow2-nat34: frame size and static sp stores / loads of the functions matching a regex in an object / ELF. usage (WSL root): spst.sh <file> <regex>
F=$1; RX=$2
B=aarch64-linux-gnu-; case "$F" in *.elf) B=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-;; esac
${B}nm -C "$F" | grep -E " [tTwW] " | grep -E "$RX" | head -6 | while read -r a t name; do
  ${B}objdump -d --no-show-raw-insn -C --disassemble="$(${B}nm "$F" | grep -E " [tTwW] " | awk -v A=$a '$1==A{print $3; exit}')" "$F" 2>/dev/null |
    awk -v n="${name:0:70}" '/sub\tsp, sp/ && !f {f=$NF} /\tst[rp].*\[sp/ {s++} /\tld[rp].*\[sp/ {l++} /^ +[0-9a-f]+:/ {i++} END {printf "%s: frame %s, %d instr, sp stores %d, sp loads %d\n", n, f, i, s, l}'
done
