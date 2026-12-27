#!/bin/bash
# perf-comb11 (WSL root): after the merge: the GEN build's overlay / ELF / scratch, and update_cullsoa2's ELF (superseded)
rm -rf /root/comb11g-ov /root/elf_update_comb11g.elf /root/pgo-chk /root/elf_update_cullsoa2.elf
rmdir /root/src-comb11g /root/comb11g-switch-build 2>/dev/null
ls -d /root/comb11* /root/src-comb11* /root/elf_update_comb11* 2>/dev/null; df -h / | tail -1
