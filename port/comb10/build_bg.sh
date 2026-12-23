#!/bin/bash
# gow2-comb10: Switch build of ext gow2-comb10 (gow2-comb9 + gow2-iopnat3 + gow2-snd + gow2-pgo + gow2-ppart, CD_NATIVE /
# PARTKEYS / PARTEEXP on by default on the Switch) with comb9's recipe (inputs-ee2 = the default's generated code + lang
# patch; PS2X_DK_DEBUG unset = release deko3d lib; PS2X_ORACLES=OFF from cmake/Oracles.cmake on the Switch), JOBS 1, nice 19.
# No 17 GB copy: /root/src-comb10 and /root/comb10-switch-build are OVERLAY mounts (private mount namespace) over
# gow2-comb9's /root/src-comb9 + /root/comb9-switch-build (read-only lower layers, never written); changed files land in
# /root/comb10-ov (kept between builds, so 10a -> 10 recompiles only the PGO sources).
# env PGO=GEN: the instrumented package (whole ps2_runtime, as gow2-pgo; own overlay TAG=comb10g, so comb10-ov keeps the
#   non-PGO objects and the USE build recompiles only the two PGO sources); dumps at env.txt GOW_PGO_DUMP_AT.
# env PGO=1: worker-only PGO (gow2-pgo2): PS2X_PGO=USE PS2X_PGO_DIR=/root/pgo-data
#   PS2X_PGO_SOURCES=src/lib/vu/ps2_vu1_core.cpp;src/lib/ps2_vif1_interpreter.cpp (the .gcda names carry
#   /root/gow2-switch-build, the bind-mount path build_private.sh always builds in).
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -u root -- env PGO=0|1 bash "/mnt/c/Users/lovas/Claude/God Of War II/port/comb10/build_bg.sh" <update name>
# cleanup: rm -rf /root/comb10-ov /root/comb10g-ov; rmdir /root/src-comb10* /root/comb10*-switch-build
G2="/mnt/c/Users/lovas/Claude/God Of War II"
LOG="$G2/port/comb10/build_$1.log"
cd /root
(
set -euo pipefail
free -g | sed -n 2p; df -h / | tail -1
T=comb10; [ "${PGO:-0}" = GEN ] && T=comb10g
O=/root/$T-ov; mkdir -p $O/su $O/sw $O/bu $O/bw /root/src-$T /root/$T-switch-build
unset PS2X_DK_DEBUG
if [ "${PGO:-0}" = GEN ]; then
  export PS2X_PGO=GEN PS2X_PGO_DIR= PS2X_PGO_SOURCES=
elif [ "${PGO:-0}" = 1 ]; then
  export PS2X_PGO=USE PS2X_PGO_DIR=/root/pgo-data PS2X_PGO_SOURCES="src/lib/vu/ps2_vu1_core.cpp;src/lib/ps2_vif1_interpreter.cpp"
else
  export PS2X_PGO=OFF PS2X_PGO_DIR= PS2X_PGO_SOURCES=
fi
echo "PS2X_PGO=$PS2X_PGO PS2X_PGO_DIR=$PS2X_PGO_DIR PS2X_PGO_SOURCES=$PS2X_PGO_SOURCES"
unshare -m bash -c "set -euo pipefail; mount --make-rprivate /
  mount -t overlay overlay -o lowerdir=/root/src-comb9,upperdir=$O/su,workdir=$O/sw /root/src-$T
  mount -t overlay overlay -o lowerdir=/root/comb9-switch-build,upperdir=$O/bu,workdir=$O/bw /root/$T-switch-build
  KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=1 nice -n 19 bash '$G2/tools/switch/build_private.sh' $T ${BRANCH:-gow2-comb10}"
ELF=/root/elf_$T.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_$T.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-size /root/elf_$1.elf
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm -C --defined-only -n /root/elf_$1.elf | gzip > "$G2/port/comb10/syms_$1.txt.gz"
du -sh $O
echo BUILD_DONE
) > "$LOG" 2>&1 &
echo $! > /root/comb10_build.pid
wait $!
echo "EXIT $?" >> "$LOG"
sync; echo 1 > /proc/sys/vm/drop_caches
