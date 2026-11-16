#!/bin/bash
# gow2-par1: mutable globals (data / bss / unique symbols) of the VU1 run path in a Switch ELF (reentrancy audit)
ELF=${1:-/root/elf_update_ee3i.elf}
aarch64-linux-gnu-nm -C -S "$ELF" | awk '$3 ~ /^[bBdDuVv]$/' | grep -E 'vu1pkt|vu1nat|vu1hle|nlit|tv::|sv::|tset|tpart|tclip|nmisc|nrun|d3::|memo|VU1Nat|ps2_zva|gsfp|vu1n' | grep -v 'guard variable' > /tmp/par1_globals.txt
wc -l < /tmp/par1_globals.txt
awk '{size=strtonum("0x"$2); $1=$2=$3=""; print size, $0}' /tmp/par1_globals.txt | sed -E 's/\(([^()]|\([^()]*\))*\)//g' | sort -k2 | cut -c1-140
