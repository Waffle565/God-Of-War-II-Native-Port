#!/bin/bash
# gow2-snd: Switch build of ext gow2-snd (= gow2-comb8 fb1ab6b + the native IOP CD read) with
# port/mile/build_sw.sh's recipe (inputs-ee2 = the default's generated code + lang patch; no PS2X_DK_DEBUG = release
# deko3d lib) in the private copies /root/src-snd + /root/snd-switch-build (copied once from gow2-comb9's
# copies), JOBS 1, nice 19, own session; ELF kept as /root/elf_<name>.elf; drops the WSL page cache at the end.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/snd/build_bg.sh" <update name>
G2="/mnt/c/Users/lovas/Claude/God Of War II"
LOG="$G2/port/snd/build_$1.log"
cd /root
(
set -euo pipefail
free -g | sed -n 2p; df -h / | tail -1
[ -d /root/src-snd ] || cp -a /root/src-comb9 /root/src-snd
[ -d /root/snd-switch-build ] || cp -a /root/comb9-switch-build /root/snd-switch-build
unset PS2X_DK_DEBUG
KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=1 nice -n 19 bash "$G2/tools/switch/build_private.sh" snd ${BRANCH:-gow2-snd}
ELF=/root/elf_snd.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_snd.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-size /root/elf_$1.elf
echo BUILD_DONE
) > "$LOG" 2>&1 &
echo $! > /root/snd_build.pid
wait $!
echo "EXIT $?" >> "$LOG"
sync; echo 1 > /proc/sys/vm/drop_caches
