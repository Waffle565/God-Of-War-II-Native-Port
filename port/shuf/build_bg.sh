#!/bin/bash
# gow2-shuf (copy of port/comb9/build_bg.sh): Switch build of ext gow2-shuf (= gow2-comb9 6dde917 + native shuffle chains)
# with comb9's recipe (inputs-ee2 = the default's generated code + lang patch; no PS2X_DK_DEBUG = release deko3d lib;
# PS2X_ORACLES=OFF as comb8 / comb9) in the private copies /root/src-shuf + /root/shuf-switch-build (gow2-rz's pair,
# renamed with the coordinator's approval), JOBS 1, nice 19; ELF kept as /root/elf_<name>.elf; drops the page cache.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/shuf/build_bg.sh" <update name>
G2="/mnt/c/Users/lovas/Claude/God Of War II"
LOG="$G2/port/shuf/build_$1.log"
cd /root
(
set -euo pipefail
free -g | sed -n 2p; df -h / | tail -1
unset PS2X_DK_DEBUG
KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=1 nice -n 19 bash "$G2/tools/switch/build_private.sh" shuf ${BRANCH:-gow2-shuf}
ELF=/root/elf_shuf.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_shuf.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-size /root/elf_$1.elf
echo BUILD_DONE
) > "$LOG" 2>&1 &
echo $! > /root/shuf_build.pid
wait $!
echo "EXIT $?" >> "$LOG"
sync; echo 1 > /proc/sys/vm/drop_caches
