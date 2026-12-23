#!/bin/bash
# gow2-iopnat3: Switch build of ext gow2-iopnat3 (gow2-comb8 fb1ab6b + the SMPD loader's native error paths) with
# port/comb8/build_bg.sh's recipe (inputs-ee2 = the default's generated code + lang patch; PS2X_DK_DEBUG unset = release
# deko3d lib; PS2X_ORACLES=OFF comes from cmake/Oracles.cmake on the Switch), JOBS 1, nice 19.
# No 17 GB copy (C: is short): /root/src-iopnat3 and /root/iopnat3-switch-build are OVERLAY mounts (private mount
# namespace) over gow2-comb9's /root/src-comb9 + /root/comb9-switch-build (read-only lower layers, never written; comb9 =
# comb8 + gow2-rz, the nearest build state); only changed files land in /root/iopnat3-ov. ELF kept as /root/elf_<name>.elf.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/iopnat3/build_bg.sh" <update name>
# cleanup: rm -rf /root/iopnat3-ov; rmdir /root/src-iopnat3 /root/iopnat3-switch-build (mount points outside the build)
G2="/mnt/c/Users/lovas/Claude/God Of War II"
LOG="$G2/port/iopnat3/build_$1.log"
cd /root
(
set -euo pipefail
free -g | sed -n 2p; df -h / | tail -1
O=/root/iopnat3-ov; mkdir -p $O/su $O/sw $O/bu $O/bw /root/src-iopnat3 /root/iopnat3-switch-build
unset PS2X_DK_DEBUG
unshare -m bash -c "set -euo pipefail; mount --make-rprivate /
  mount -t overlay overlay -o lowerdir=/root/src-comb9,upperdir=$O/su,workdir=$O/sw /root/src-iopnat3
  mount -t overlay overlay -o lowerdir=/root/comb9-switch-build,upperdir=$O/bu,workdir=$O/bw /root/iopnat3-switch-build
  KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=1 nice -n 19 bash '$G2/tools/switch/build_private.sh' iopnat3 gow2-iopnat3"
ELF=/root/elf_iopnat3.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_iopnat3.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-size /root/elf_$1.elf
du -sh $O
echo BUILD_DONE
) > "$LOG" 2>&1 &
echo $! > /root/iopnat3_build.pid
wait $!
echo "EXIT $?" >> "$LOG"
sync; echo 1 > /proc/sys/vm/drop_caches
