#!/bin/bash
# gow2-pgo (copy of port/c3/build_sw.sh, private tag "pgo": /root/src-pgo + /root/pgo-switch-build = cp -a of the mile
# copies, 2026-12-22): Switch build of ext branch gow2-pgo on the default's inputs /root/g2sw/inputs-ee2 (lang patch /
# overlay), then the update package; ELF kept as /root/elf_<name>.elf, symbols port/pgo/syms_<name>.txt.gz.
# env PS2X_PGO=OFF|GEN|USE, PS2X_PGO_DIR=<WSL folder of .gcda> (USE) -> switch/build.sh -> CMake (ps2_runtime only).
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
free -g | sed -n 2p
df -h / | tail -1
echo "PS2X_PGO=${PS2X_PGO:-OFF} PS2X_PGO_DIR=${PS2X_PGO_DIR:-} PS2X_PGO_SOURCES=${PS2X_PGO_SOURCES:-}"
PS2X_PGO_SOURCES="${PS2X_PGO_SOURCES:-}"   # comma-separated (wsl.exe splits a command line at ";")
export PS2X_PGO="${PS2X_PGO:-OFF}" PS2X_PGO_DIR="${PS2X_PGO_DIR:-}" PS2X_PGO_SOURCES="${PS2X_PGO_SOURCES//,/;}"
KEEP=99 INPUTS=${INPUTS:-/root/g2sw/inputs-ee2} JOBS=${JOBS:-1} bash "$G2/tools/switch/build_private.sh" pgo ${BRANCH:-gow2-pgo}
ELF=/root/elf_pgo.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_pgo.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm -C --defined-only -n /root/elf_$1.elf | gzip > "$G2/port/pgo/syms_$1.txt.gz"
echo BUILD_DONE
