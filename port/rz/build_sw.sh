#!/bin/bash
# gow2-rz (copy of port/c3/build_sw.sh, private tag "rz": /root/src-rz + /root/rz-switch-build = the c3 copies renamed,
# 2026-12-22): Switch build of ext branch gow2-rz on the default's inputs /root/g2sw/inputs-ee2 (lang patch / overlay),
# JOBS 1, then the update package; ELF kept as /root/elf_<name>.elf, symbols port/rz/syms_<name>.txt.gz.
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
free -g | sed -n 2p
df -h / | tail -1
KEEP=99 INPUTS=${INPUTS:-/root/g2sw/inputs-ee2} JOBS=${JOBS:-1} bash "$G2/tools/switch/build_private.sh" rz ${BRANCH:-gow2-rz}
ELF=/root/elf_rz.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_rz.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm -C --defined-only -n /root/elf_$1.elf | gzip > "$G2/port/rz/syms_$1.txt.gz"
echo BUILD_DONE
