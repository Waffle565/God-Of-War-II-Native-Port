#!/bin/bash
# gow2-vu1vis: Switch build of ext gow2-vu1vis (port/mile/build_sw.sh's recipe in private copies /root/src-vu1vis +
# /root/vu1vis-switch-build, made once from the mile copies = update_comb7's tree), JOBS 1, nice 19, own session; then
# the update package, the ELF kept as /root/elf_<name>.elf, sizes, symbols; drops the WSL page cache at the end.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/vu1vis/build_bg.sh" <update name>
G2="/mnt/c/Users/lovas/Claude/God Of War II"
LOG="$G2/port/vu1vis/build_$1.log"
cd /root
(
set -euo pipefail
free -g | sed -n 2p; df -h / | tail -1
[ -d /root/src-vu1vis ] || cp -a /root/src-mile /root/src-vu1vis
[ -d /root/vu1vis-switch-build ] || cp -a /root/mile-switch-build /root/vu1vis-switch-build
KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=1 bash "$G2/tools/switch/build_private.sh" vu1vis ${BRANCH:-gow2-vu1vis}
ELF=/root/elf_vu1vis.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_vu1vis.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-size /root/elf_$1.elf
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm -C --defined-only -n /root/elf_$1.elf | gzip > "$G2/port/vu1vis/syms_$1.txt.gz"
echo BUILD_DONE
) > "$LOG" 2>&1 &
echo $! > /root/vu1vis_build.pid
wait $!
echo "EXIT $?" >> "$LOG"
sync; echo 1 > /proc/sys/vm/drop_caches
