#!/bin/bash
# gow2-nat35: nm (mangled, with sizes) of /root/elf_<upd>.elf -> port/nat35/symsm_<upd>.txt.gz (mkorder.py)
NM=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm
$NM -S --defined-only -n /root/elf_$1.elf | grep -E ' [tTwW] ' | gzip > "/mnt/c/Users/lovas/Claude/God Of War II/port/nat35/symsm_$1.txt.gz"
ls -la "/mnt/c/Users/lovas/Claude/God Of War II/port/nat35/symsm_$1.txt.gz"
