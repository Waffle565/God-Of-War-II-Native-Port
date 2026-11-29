#!/bin/bash
# gow2-ram (copy of port/mile/build_sw.sh, private tag "ram": /root/src-ram + /root/ram-switch-build = cp -a of the mile
# copies that built update_comb3): Switch build of ext branch gow2-ram on the default's inputs /root/g2sw/inputs-ee2
# (lang patch / overlay), JOBS 1, then the update package; ELF kept as /root/elf_<name>.elf.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash ".../port/ram/build_bg.sh" <update name>
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
free -g | sed -n 2p
df -h / | tail -1
KEEP=99 INPUTS=${INPUTS:-/root/g2sw/inputs-ee2} JOBS=${JOBS:-1} bash "$G2/tools/switch/build_private.sh" ram ${BRANCH:-gow2-ram}
ELF=/root/elf_ram.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_ram.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
echo BUILD_DONE
