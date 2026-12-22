#!/bin/bash
# gow2-tex (copy of port/rz/build_sw.sh, private tag "tex": /root/src-tex + /root/tex-switch-build = copies of the rz
# ones, 2026-12-22): Switch build of ext branch gow2-tex on the default's inputs /root/g2sw/inputs-ee2 (lang patch /
# overlay), JOBS 1, then the update package; ELF kept as /root/elf_<name>.elf, symbols port/tex/syms_<name>.txt.gz.
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
free -g | sed -n 2p
df -h / | tail -1
KEEP=99 INPUTS=${INPUTS:-/root/g2sw/inputs-ee2} JOBS=${JOBS:-1} bash "$G2/tools/switch/build_private.sh" tex ${BRANCH:-gow2-tex}
ELF=/root/elf_tex.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_tex.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm -C --defined-only -n /root/elf_$1.elf | gzip > "$G2/port/tex/syms_$1.txt.gz"
echo BUILD_DONE
