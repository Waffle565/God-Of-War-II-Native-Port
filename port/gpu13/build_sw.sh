#!/bin/bash
# gow2-gpu13: Switch build of ext branch gow2-gpu13 (gow2-switch + the worker changes) on the default's inputs
# (/root/g2sw/inputs-ee2, as update_ee3v). Private copies /root/src-gpu13 + /root/gpu13-switch-build (cp -a of ee3's once),
# JOBS 1, then the update package (lang patch: make_update.sh).
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/gpu13/build_sw.sh" <update name>
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
free -g | sed -n 2p
df -h / | tail -1
[ "$(free -g | awk 'NR==2{print $7}')" -ge 6 ] || { echo "less than 6 GB free: no build"; exit 1; }
[ -d /root/src-gpu13 ] || mv /root/src-gpu12 /root/src-gpu13
[ -d /root/gpu13-switch-build ] || mv /root/gpu12-switch-build /root/gpu13-switch-build
KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=${JOBS:-1} bash "$G2/tools/switch/build_private.sh" gpu13 ${BRANCH:-gow2-gpu13}
ELF=/root/elf_gpu13.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_gpu13.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
cd /root && ls -t elf_update_gpu13*.elf 2>/dev/null | tail -n +4 | xargs -r rm -f
echo BUILD_DONE
