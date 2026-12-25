#!/bin/bash
# cpu-cut1: Switch build of ext gow2-cpu1 (gow2-comb10 3bffa1f + GOW_GS_DRAWCACHE, default off, port/cpu1/README.md)
# = port/stg1/build_bg.sh (= port/comb10/build_bg.sh) with its own overlay TAG cpu1. Incremental: the lower
# layers are comb10's finished update_comb10 build (/root/comb10-ov upper dirs, read-only here) stacked on gow2-comb9's
# /root/src-comb9 + /root/comb9-switch-build, so only the changed sources rebuild; nothing below /root/cpu1-ov is written.
# Default PGO=1 (worker-only PGO with /root/pgo-data, as update_comb10); PS2X_ORACLES=OFF / PS2X_DK_DEBUG unset (CMake cache
# of comb10); INPUTS=/root/g2sw/inputs-ee2 (the default's generated code + lang patch). JOBS 4 (<= 6), nice 19.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -u root -- env PGO=1 bash "/mnt/c/Users/lovas/Claude/God Of War II/port/cpu1/build_bg.sh" update_cpu1
# cleanup: rm -rf /root/cpu1-ov; rmdir /root/src-cpu1 /root/cpu1-switch-build
G2="/mnt/c/Users/lovas/Claude/God Of War II"
LOG="$G2/port/cpu1/build_$1.log"
cd /root
(
set -euo pipefail
free -g | sed -n 2p; df -h / | tail -1
T=cpu1
O=/root/$T-ov; mkdir -p $O/su $O/sw $O/bu $O/bw /root/src-$T /root/$T-switch-build
unset PS2X_DK_DEBUG
if [ "${PGO:-1}" = 1 ]; then
  export PS2X_PGO=USE PS2X_PGO_DIR=/root/pgo-data PS2X_PGO_SOURCES="src/lib/vu/ps2_vu1_core.cpp;src/lib/ps2_vif1_interpreter.cpp"
else
  echo "only PGO=1 (update_comb10's profile) is supported"; exit 1
fi
echo "PS2X_PGO=$PS2X_PGO PS2X_PGO_DIR=$PS2X_PGO_DIR PS2X_PGO_SOURCES=$PS2X_PGO_SOURCES"
unshare -m bash -c "set -euo pipefail; mount --make-rprivate /
  mount -t overlay overlay -o lowerdir=/root/comb10-ov/su:/root/src-comb9,upperdir=$O/su,workdir=$O/sw /root/src-$T
  mount -t overlay overlay -o lowerdir=/root/comb10-ov/bu:/root/comb9-switch-build,upperdir=$O/bu,workdir=$O/bw /root/$T-switch-build
  KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=${JOBS:-4} nice -n 19 bash '$G2/tools/switch/build_private.sh' $T gow2-cpu1"
ELF=/root/elf_$T.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_$T.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-size /root/elf_$1.elf
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm -C --defined-only -n /root/elf_$1.elf | gzip > "$G2/port/cpu1/syms_$1.txt.gz"
du -sh $O
echo BUILD_DONE
) > "$LOG" 2>&1 &
echo $! > /root/cpu1_build.pid
wait $!
echo "EXIT $?" >> "$LOG"
sync; echo 1 > /proc/sys/vm/drop_caches
