#!/bin/bash
# gow2-ee3: Switch build of ext branch gow2-ee3 (in-place VIF1 chains) on the default's inputs (/root/g2sw/inputs-ee2 =
# update_ee2b's: register locals + direct calls + natives + check glue). Private copies /root/src-ee3 +
# /root/ee3-switch-build (taken over from gow2-ee2's), JOBS 1, then the update package.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/ee3/build_sw.sh" <update name>
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
free -g | sed -n 2p
df -h / | tail -1
[ -d /root/src-ee3 ] || mv /root/src-ee2 /root/src-ee3
[ -d /root/ee3-switch-build ] || mv /root/ee2-switch-build /root/ee3-switch-build
KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=${JOBS:-1} bash "$G2/tools/switch/build_private.sh" ee3 ${BRANCH:-gow2-ee3}
ELF=/root/elf_ee3.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_ee3.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
cd /root && ls -t elf_update_ee3*.elf 2>/dev/null | tail -n +3 | xargs -r rm -f
echo BUILD_DONE
