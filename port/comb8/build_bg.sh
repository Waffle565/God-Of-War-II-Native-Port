#!/bin/bash
# gow2-comb8: Switch build of ext gow2-comb8 (= gow2-comb4 e0079f4 + gow2-iopnat dd78ee5 + gow2-vu1vis c212cd6) with
# port/mile/build_sw.sh's recipe (inputs-ee2 = the default's generated code + lang patch; no PS2X_DK_DEBUG = release
# deko3d lib) in the private copies /root/src-comb8 + /root/comb8-switch-build (moved from gow2-iopnat's copies, which
# comb8 supersedes), JOBS 1, nice 19, own session; ELF kept as /root/elf_<name>.elf; drops the WSL page cache at the end.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/comb8/build_bg.sh" <update name>
G2="/mnt/c/Users/lovas/Claude/God Of War II"
LOG="$G2/port/comb8/build_$1.log"
cd /root
(
set -euo pipefail
free -g | sed -n 2p; df -h / | tail -1
[ -d /root/src-comb8 ] || { [ -d /root/src-iopnat ] && mv /root/src-iopnat /root/src-comb8 || cp -a /root/src-mile /root/src-comb8; }
[ -d /root/comb8-switch-build ] || { [ -d /root/iopnat-switch-build ] && mv /root/iopnat-switch-build /root/comb8-switch-build || cp -a /root/mile-switch-build /root/comb8-switch-build; }
unset PS2X_DK_DEBUG
KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=1 nice -n 19 bash "$G2/tools/switch/build_private.sh" comb8 ${BRANCH:-gow2-comb8}
ELF=/root/elf_comb8.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_comb8.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-size /root/elf_$1.elf
echo BUILD_DONE
) > "$LOG" 2>&1 &
echo $! > /root/comb8_build.pid
wait $!
echo "EXIT $?" >> "$LOG"
sync; echo 1 > /proc/sys/vm/drop_caches
