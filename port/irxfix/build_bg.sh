#!/bin/bash
# gow2-irxfix: Switch build recipe of ext gow2-irxfix (gow2-comb10 3bffa1f + the native SMPD 0x4ac8 bank-0/-1 path and
# 0x5584's stream eviction, docs/iop-native.md "SMPD 0x4ac8 error 0x14 and 0x5584's STREAMER KILL") = port/comb10/build_bg.sh
# with its own overlay TAG irxfix (/root/irxfix-ov over gow2-comb9's /root/src-comb9 + /root/comb9-switch-build, as comb10's:
# comb10-ov is not touched), default PGO=1 (worker-only PGO, comb10's default package update_comb10). NOT RUN by gow2-irxfix.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -u root -- env PGO=1 bash "/mnt/c/Users/lovas/Claude/God Of War II/port/irxfix/build_bg.sh" update_irxfix
# cleanup: rm -rf /root/irxfix-ov; rmdir /root/src-irxfix /root/irxfix-switch-build
G2="/mnt/c/Users/lovas/Claude/God Of War II"
LOG="$G2/port/irxfix/build_$1.log"
cd /root
(
set -euo pipefail
free -g | sed -n 2p; df -h / | tail -1
T=irxfix
O=/root/$T-ov; mkdir -p $O/su $O/sw $O/bu $O/bw /root/src-$T /root/$T-switch-build
unset PS2X_DK_DEBUG
if [ "${PGO:-1}" = GEN ]; then
  export PS2X_PGO=GEN PS2X_PGO_DIR= PS2X_PGO_SOURCES=
elif [ "${PGO:-1}" = 1 ]; then
  export PS2X_PGO=USE PS2X_PGO_DIR=/root/pgo-data PS2X_PGO_SOURCES="src/lib/vu/ps2_vu1_core.cpp;src/lib/ps2_vif1_interpreter.cpp"
else
  export PS2X_PGO=OFF PS2X_PGO_DIR= PS2X_PGO_SOURCES=
fi
echo "PS2X_PGO=$PS2X_PGO PS2X_PGO_DIR=$PS2X_PGO_DIR PS2X_PGO_SOURCES=$PS2X_PGO_SOURCES"
unshare -m bash -c "set -euo pipefail; mount --make-rprivate /
  mount -t overlay overlay -o lowerdir=/root/src-comb9,upperdir=$O/su,workdir=$O/sw /root/src-$T
  mount -t overlay overlay -o lowerdir=/root/comb9-switch-build,upperdir=$O/bu,workdir=$O/bw /root/$T-switch-build
  KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=1 nice -n 19 bash '$G2/tools/switch/build_private.sh' $T gow2-irxfix"
ELF=/root/elf_$T.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_$T.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-size /root/elf_$1.elf
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm -C --defined-only -n /root/elf_$1.elf | gzip > "$G2/port/irxfix/syms_$1.txt.gz"
du -sh $O
echo BUILD_DONE
) > "$LOG" 2>&1 &
echo $! > /root/irxfix_build.pid
wait $!
echo "EXIT $?" >> "$LOG"
sync; echo 1 > /proc/sys/vm/drop_caches
