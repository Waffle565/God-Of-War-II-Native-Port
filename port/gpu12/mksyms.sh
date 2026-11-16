#!/bin/bash
# gow2-gpu12: nm -C of /root/elf_<upd>.elf -> port/gpu12/syms_<upd>.txt.gz ; prints memmove/memcpy ranges
NM=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm
O="/mnt/c/Users/lovas/Claude/God Of War II/port/gpu12/syms_$1.txt.gz"
$NM -C --defined-only -n /root/elf_$1.elf | gzip > "$O"
zcat "$O" | grep -A1 -E " (memmove|memcpy|memset)$"
