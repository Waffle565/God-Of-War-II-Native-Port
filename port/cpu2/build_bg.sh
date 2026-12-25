#!/bin/bash
# cpu-cut1 / cpu2 (port/cpu2/README.md): Switch builds of ext gow2-cpu2 (= gow2-irxfix 6947872 + GOW_GS_DRAWCACHE + the
# items' env flags), comb10's recipe otherwise (inputs-ee2 = the default's generated code + lang patch, PS2X_DK_DEBUG
# unset, PS2X_ORACLES=OFF from the CMake cache), JOBS ${JOBS:-4} (<= 6), nice 19. HEAVY: run only on the coordinator's go.
#   PGO=GEN  -> instrumented package (whole ps2_runtime, PS2X_PGO=GEN; counters dumped at env.txt GOW_PGO_DUMP_AT), own
#               overlay TAG cpu2g (lower: /root/irxfix-ov over gow2-comb9's pair, read-only)
#   PGO=1    -> worker-only PGO USE with the NEW profile /root/pgo-data-cpu2 (port/cpu2/merge.sh), overlay TAG cpu2
#               (lower: /root/irxfix-ov, so only the changed sources + the two PGO sources rebuild)
# The .gcda names carry /root/gow2-switch-build (build_private.sh's bind-mount path), so GEN and USE match.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -u root -- env PGO=GEN|1 bash "/mnt/c/Users/lovas/Claude/God Of War II/port/cpu2/build_bg.sh" <update name>
# cleanup: rm -rf /root/cpu2-ov /root/cpu2g-ov; rmdir /root/src-cpu2* /root/cpu2*-switch-build
G2="/mnt/c/Users/lovas/Claude/God Of War II"
LOG="$G2/port/cpu2/build_$1.log"
cd /root
(
set -euo pipefail
free -g | sed -n 2p; df -h / | tail -1
T=cpu2; [ "${PGO:-1}" = GEN ] && T=cpu2g
O=/root/$T-ov; mkdir -p $O/su $O/sw $O/bu $O/bw /root/src-$T /root/$T-switch-build
unset PS2X_DK_DEBUG
if [ "${PGO:-1}" = GEN ]; then
  export PS2X_PGO=GEN PS2X_PGO_DIR= PS2X_PGO_SOURCES=
elif [ "${PGO:-1}" = 1 ]; then
  [ -d /root/pgo-data-cpu2 ] || { echo "no /root/pgo-data-cpu2: run port/cpu2/merge.sh after the GEN session"; exit 1; }
  export PS2X_PGO=USE PS2X_PGO_DIR=/root/pgo-data-cpu2 PS2X_PGO_SOURCES="src/lib/vu/ps2_vu1_core.cpp;src/lib/ps2_vif1_interpreter.cpp"
else
  echo "PGO=GEN or PGO=1 only"; exit 1
fi
echo "PS2X_PGO=$PS2X_PGO PS2X_PGO_DIR=$PS2X_PGO_DIR PS2X_PGO_SOURCES=$PS2X_PGO_SOURCES"
unshare -m bash -c "set -euo pipefail; mount --make-rprivate /
  mount -t overlay overlay -o lowerdir=/root/irxfix-ov/su:/root/src-comb9,upperdir=$O/su,workdir=$O/sw /root/src-$T
  mount -t overlay overlay -o lowerdir=/root/irxfix-ov/bu:/root/comb9-switch-build,upperdir=$O/bu,workdir=$O/bw /root/$T-switch-build
  KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=${JOBS:-4} nice -n 19 bash '$G2/tools/switch/build_private.sh' $T gow2-cpu2"
ELF=/root/elf_$T.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_$T.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-size /root/elf_$1.elf
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm -C --defined-only -n /root/elf_$1.elf | gzip > "$G2/port/cpu2/syms_$1.txt.gz"
du -sh $O
echo BUILD_DONE
) > "$LOG" 2>&1 &
echo $! > /root/cpu2_build.pid
( while kill -0 $(cat /root/cpu2_build.pid) 2>/dev/null; do free -m | awk 'NR==2{print $3}'; sleep 20; done ) | sort -n | tail -1 > "$G2/port/cpu2/peak_$1.txt" &
wait $(cat /root/cpu2_build.pid)
echo "EXIT $?" >> "$LOG"
sync; echo 3 > /proc/sys/vm/drop_caches
