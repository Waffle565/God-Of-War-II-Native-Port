#!/bin/bash
# gow2-nat33: nm -C of /root/elf_<upd>.elf -> port/nat33/syms_<upd>.txt.gz (cmpprof.py / annot.py)
NM=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm
$NM -C /root/elf_$1.elf | gzip > "/mnt/c/Users/lovas/Claude/God Of War II/port/nat33/syms_$1.txt.gz"
ls -la "/mnt/c/Users/lovas/Claude/God Of War II/port/nat33/syms_$1.txt.gz"
