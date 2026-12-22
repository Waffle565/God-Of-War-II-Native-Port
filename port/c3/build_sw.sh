#!/bin/bash
# gow2-c3 (copy of port/ram/build_sw.sh, private tag "c3": /root/src-c3 + /root/c3-switch-build = cp -a of the mile copies,
# 2026-12-22): Switch build of ext branch gow2-c3 on the default's inputs /root/g2sw/inputs-ee2 (lang patch / overlay),
# JOBS 1, then the update package; ELF kept as /root/elf_<name>.elf, symbols port/c3/syms_<name>.txt.gz.
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
free -g | sed -n 2p
df -h / | tail -1
KEEP=99 INPUTS=${INPUTS:-/root/g2sw/inputs-ee2} JOBS=${JOBS:-1} bash "$G2/tools/switch/build_private.sh" c3 ${BRANCH:-gow2-c3}
ELF=/root/elf_c3.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_c3.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm -C --defined-only -n /root/elf_$1.elf | gzip > "$G2/port/c3/syms_$1.txt.gz"
echo BUILD_DONE
