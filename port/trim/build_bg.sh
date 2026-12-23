#!/bin/bash
# gow2-trim: copy of port/comb10/build_bg.sh without PGO (PS2X_PGO=OFF, as update_comb10a): Switch build of ext gow2-trim
# (= gow2-comb10 a09a0fe + the worker trims) with comb9's recipe (inputs-ee2 = the default's generated code + lang patch;
# PS2X_DK_DEBUG unset = release deko3d lib; PS2X_ORACLES=OFF on the Switch from cmake/Oracles.cmake), JOBS 1, nice 19.
# No 17 GB copy: /root/src-trim and /root/trim-switch-build are OVERLAY mounts (private mount namespace) over gow2-comb9's
# /root/src-comb9 + /root/comb9-switch-build (read-only lower layers, never written); changed files land in /root/trim-ov
# (kept between builds: trim1 -> trim2 recompiles only what changed).
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/trim/build_bg.sh" <update name>
# cleanup: rm -rf /root/trim-ov; rmdir /root/src-trim /root/trim-switch-build
G2="/mnt/c/Users/lovas/Claude/God Of War II"
LOG="$G2/port/trim/build_$1.log"
cd /root
(
set -euo pipefail
free -g | sed -n 2p; df -h / | tail -1
T=trim
O=/root/$T-ov; mkdir -p $O/su $O/sw $O/bu $O/bw /root/src-$T /root/$T-switch-build
unset PS2X_DK_DEBUG
export PS2X_PGO=OFF PS2X_PGO_DIR= PS2X_PGO_SOURCES=
echo "PS2X_PGO=$PS2X_PGO"
unshare -m bash -c "set -euo pipefail; mount --make-rprivate /
  mount -t overlay overlay -o lowerdir=/root/src-comb9,upperdir=$O/su,workdir=$O/sw /root/src-$T
  mount -t overlay overlay -o lowerdir=/root/comb9-switch-build,upperdir=$O/bu,workdir=$O/bw /root/$T-switch-build
  KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=1 nice -n 19 bash '$G2/tools/switch/build_private.sh' $T ${BRANCH:-gow2-trim}"
ELF=/root/elf_$T.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_$T.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-size /root/elf_$1.elf
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm -C --defined-only -n /root/elf_$1.elf | gzip > "$G2/port/trim/syms_$1.txt.gz"
du -sh $O
echo BUILD_DONE
) > "$LOG" 2>&1 &
echo $! > /root/trim_build.pid
wait $!
echo "EXIT $?" >> "$LOG"
sync; echo 1 > /proc/sys/vm/drop_caches
