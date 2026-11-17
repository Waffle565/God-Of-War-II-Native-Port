#!/bin/bash
# gow2-gpu20: Switch build of ext branch gow2-gpu20 (private copies, renamed from gpu14 leftovers) (GS thread / deko3d backend CPU cost) on the default's inputs
# (/root/g2sw/inputs-ee2 = update_ee2b's, read only). Private copies /root/src-gpu20 + /root/gpu20-switch-build
# (cp -a of gow2-ee3's), JOBS 1, then the update package; ELF kept as /root/elf_<name>.elf (last 3 of gpu11's kept).
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/gpu14/build_sw.sh" <update name>
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
free -g | sed -n 2p
df -h / | tail -1
KEEP=99 INPUTS=${INPUTS:-/root/g2sw/inputs-ee2} JOBS=${JOBS:-1} bash "$G2/tools/switch/build_private.sh" gpu20 ${BRANCH:-gow2-gpu20}
ELF=/root/elf_gpu20.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_gpu20.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm -C --defined-only -n /root/elf_$1.elf | gzip > "$G2/port/gpu20/syms_$1.txt.gz"
cd /root && ls -t elf_update_gpu20*.elf 2>/dev/null | tail -n +4 | xargs -r rm -f
echo BUILD_DONE
