#!/bin/bash
# gow2-iopnat: Switch build of ext branch gow2-iopnat (port/mile/build_sw.sh flow with private copies /root/src-iopnat +
# /root/iopnat-switch-build, cp -a of mile's once), nice 19, JOBS 1, then the WSL page cache dropped.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -u root -- bash ".../port/iopnat/build_bg.sh" <update name>
G2="/mnt/c/Users/lovas/Claude/God Of War II"
cd /root
[ -d /root/src-iopnat ] || cp -a /root/src-mile /root/src-iopnat
[ -d /root/iopnat-switch-build ] || cp -a /root/mile-switch-build /root/iopnat-switch-build
(
set -e
free -g | sed -n 2p; df -h / | tail -1
KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=1 nice -n 19 bash "$G2/tools/switch/build_private.sh" iopnat ${BRANCH:-gow2-iopnat}
ELF=/root/elf_iopnat.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_iopnat.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
echo BUILD_DONE
) > "$G2/port/iopnat/build_$1.log" 2>&1
echo "EXIT $?" >> "$G2/port/iopnat/build_$1.log"
sync; echo 1 > /proc/sys/vm/drop_caches
