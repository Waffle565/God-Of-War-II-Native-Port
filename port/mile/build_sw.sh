#!/bin/bash
# gpu-res gow2-mile: Switch build of ext branch gow2-mile (gow2-gen + gow2-switch's gpu25) on the default's inputs
# (/root/g2sw/inputs-ee2 = update_ee2b's generated code, lang patch / overlay, read only). Private copies /root/src-mile +
# /root/mile-switch-build (cp -a of gpu20's), JOBS 1, then the update package; ELF kept as /root/elf_<name>.elf.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/mile/build_sw.sh" <update name>
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
free -g | sed -n 2p
df -h / | tail -1
KEEP=99 INPUTS=${INPUTS:-/root/g2sw/inputs-ee2} JOBS=${JOBS:-1} bash "$G2/tools/switch/build_private.sh" mile ${BRANCH:-gow2-mile}
ELF=/root/elf_mile.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_mile.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm -C --defined-only -n /root/elf_$1.elf | gzip > "$G2/port/mile/syms_$1.txt.gz"
echo BUILD_DONE
