#!/bin/bash
# gow2-pwr (docs/performance.md "Power"): Switch build of ext gow2-pwr (= gow2-comb10 3bffa1f + the power meter and the
# clock governor, both env gated, default off) with update_comb10's recipe (port/comb10/build_bg.sh PGO=1: worker-only PGO from /root/pgo-data,
# whose two sources gow2-pwr does not touch; inputs-ee2; release deko3d lib; JOBS 1, nice 19).
# No copy: /root/src-pwr and /root/pwr-switch-build are OVERLAY mounts (private mount namespace) with two read-only
# lower layers each, comb10's upper (/root/comb10-ov/su, /bu: update_comb10's state) over gow2-comb9's
# /root/src-comb9 / /root/comb9-switch-build; changed files land in /root/pwr-ov. Then only gow2-pwr's files recompile.
# Do not run while a comb10 build (build_bg.sh, which writes comb10-ov) runs.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/pwr/build_sw.sh" <update name, e.g. update_pwr1>
# output port/switch/out/<name> (NOT installed, CURRENT_DEFAULT untouched); log port/pwr/build_<name>.log
# cleanup: rm -rf /root/pwr-ov /root/elf_<name>.elf; rmdir /root/src-pwr /root/pwr-switch-build
G2="/mnt/c/Users/lovas/Claude/God Of War II"
LOG="$G2/port/pwr/build_$1.log"
cd /root
(
set -euo pipefail
free -g | sed -n 2p; df -h / | tail -1
T=pwr; O=/root/$T-ov; mkdir -p $O/su $O/sw $O/bu $O/bw /root/src-$T /root/$T-switch-build
unset PS2X_DK_DEBUG
export PS2X_PGO=USE PS2X_PGO_DIR=/root/pgo-data PS2X_PGO_SOURCES="src/lib/vu/ps2_vu1_core.cpp;src/lib/ps2_vif1_interpreter.cpp"
echo "PS2X_PGO=$PS2X_PGO PS2X_PGO_DIR=$PS2X_PGO_DIR PS2X_PGO_SOURCES=$PS2X_PGO_SOURCES"
unshare -m bash -c "set -euo pipefail; mount --make-rprivate /
  mount -t overlay overlay -o lowerdir=/root/comb10-ov/su:/root/src-comb9,upperdir=$O/su,workdir=$O/sw /root/src-$T
  mount -t overlay overlay -o lowerdir=/root/comb10-ov/bu:/root/comb9-switch-build,upperdir=$O/bu,workdir=$O/bw /root/$T-switch-build
  KEEP=99 INPUTS=/root/g2sw/inputs-ee2 JOBS=1 nice -n 19 bash '$G2/tools/switch/build_private.sh' $T gow2-pwr"
ELF=/root/elf_$T.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
mv /root/elf_$T.elf /root/elf_$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-size /root/elf_$1.elf
du -sh $O
echo BUILD_DONE
) > "$LOG" 2>&1 &
wait $!
echo "EXIT $?" >> "$LOG"
sync; echo 1 > /proc/sys/vm/drop_caches
